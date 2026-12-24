// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Owns the connection (real adapter or Demo), runs the ELM327 start-up and the live polling loop,
// and reads or clears trouble codes. Everything happens on the device; nothing is sent anywhere else.

import Foundation
import Observation

enum ConnectionState: Equatable, Sendable {
    case idle
    case scanning
    case connecting(String)
    case initializing(String)
    case connected(String)
    case failed(String)

    var isConnected: Bool { if case .connected = self { true } else { false } }

    var label: String {
        switch self {
        case .idle: "Not connected"
        case .scanning: "Searching…"
        case .connecting(let name): "Connecting to \(name)…"
        case .initializing(let name): "Starting \(name)…"
        case .connected(let name): name
        case .failed: "Connection failed"
        }
    }
}

@MainActor
@Observable
final class OBDManager {
    private(set) var state: ConnectionState = .idle
    private(set) var live = LiveData()
    private(set) var rawReplies: [String: String] = [:]
    private(set) var activeCodes: [DTC] = []
    private(set) var pendingCodes: [DTC] = []
    private(set) var permanentCodes: [DTC] = []
    /// What the last fault check covered. Nil until codes have been read.
    private(set) var codeScan: CodeScan?
    /// Raw CAN identifiers of the units that answered the last code read, e.g. ["7E8", "7E9"].
    private var answeringECUs: [String] = []
    private(set) var protocolName: String?
    private(set) var adapterVersion: String?
    private(set) var console: [ConsoleEntry] = []
    private(set) var lastFrameMilliseconds: Int?
    private(set) var discovered: [DiscoveredAdapter] = []
    private(set) var bluetoothStatus = "Bluetooth not started"
    private(set) var isReadingCodes = false
    private(set) var lastError: String?
    private(set) var isDemo = false

    /// Live polling interval between full cycles.
    var pollInterval: Duration = .milliseconds(250)

    private var transport: OBDTransport?
    private var ble: BLELink?
    private var pollTask: Task<Void, Never>?
    let demoDevice = DemoELM327()
    private var lastTick = Date()
    private var isBusy = false

    init() {
        AppDefaults.register()
    }

    var demoThrottle: Double {
        get { demoDevice.throttle }
        set { demoDevice.throttle = newValue }
    }

    var sourceName: String {
        if case .connected(let name) = state { return name }
        return "Not connected"
    }

    // MARK: Demo

    func startDemo() async {
        stopPolling()
        ble?.disconnect()
        isDemo = true
        await start(with: DemoTransport(device: demoDevice), name: "Demo car")
    }

    func stopDemo() {
        guard isDemo else { return }
        disconnect()
    }

    // MARK: Bluetooth

    func startScan() {
        if isDemo { disconnect() }
        let link = ble ?? makeLink()
        ble = link
        discovered = []
        state = .scanning
        link.startScan()
    }

    func stopScan() {
        ble?.stopScan()
        if state == .scanning { state = .idle }
    }

    func connect(to adapter: DiscoveredAdapter) {
        guard let ble else { return }
        state = .connecting(adapter.name)
        ble.connect(adapter.id)
    }

    func disconnect() {
        stopPolling()
        if !isDemo { ble?.disconnect() }
        transport = nil
        isDemo = false
        state = .idle
        live = LiveData()
        protocolName = nil
        activeCodes = []
        pendingCodes = []
        permanentCodes = []
        codeScan = nil
        answeringECUs = []
    }

    private func makeLink() -> BLELink {
        let link = BLELink()
        link.onEvent = { [weak self] event in self?.handle(event) }
        return link
    }

    private func handle(_ event: BLEEvent) {
        switch event {
        case .state(let text, let poweredOn):
            bluetoothStatus = text
            if !poweredOn, state == .scanning { state = .failed(text) }
        case .discovered(let adapter):
            if let index = discovered.firstIndex(where: { $0.id == adapter.id }) {
                discovered[index].rssi = adapter.rssi
            } else {
                discovered.append(adapter)
                discovered.sort { ($0.likelyOBD ? 0 : 1, -$0.rssi) < ($1.likelyOBD ? 0 : 1, -$1.rssi) }
            }
        case .connected(let name):
            state = .initializing(name)
        case .ready(let name):
            guard let ble else { return }
            Task { await start(with: ble, name: name) }
        case .failed(let message):
            lastError = message
            state = .failed(message)
        case .disconnected(let message):
            stopPolling()
            transport = nil
            if let message { lastError = message }
            state = .idle
        }
    }

    // MARK: Session

    private func start(with transport: OBDTransport, name: String) async {
        self.transport = transport
        state = .initializing(name)
        do {
            let reset = try await command("ATZ", timeout: .seconds(4))
            adapterVersion = ELM327.lines(reset).last
            for cmd in ELM327.initSequence.dropFirst() {
                _ = try await command(cmd, timeout: .seconds(2))
            }
            // The first request makes the adapter search for the car's protocol, which can take a few seconds.
            _ = try? await command("0100", timeout: .seconds(12))
            protocolName = ELM327.protocolName(try await command("ATDP", timeout: .seconds(2)))
            state = .connected(name)
            await readCodes()
            startPolling()
        } catch {
            let message = (error as? ELM327.ReplyError)?.message ?? error.localizedDescription
            lastError = message
            state = .failed(message)
        }
    }

    /// Sends one command, logs it in the console and records how long the round trip took.
    @discardableResult
    func command(_ text: String, timeout: Duration = .seconds(3)) async throws -> String {
        // One command at a time: the ELM327 is a strict request–reply device.
        while isBusy { try await Task.sleep(for: .milliseconds(5)) }
        guard let transport else { throw ELM327.ReplyError.unableToConnect }
        isBusy = true
        defer { isBusy = false }
        log(.sent, text)
        let started = ContinuousClock.now
        do {
            let reply = try await transport.send(text, timeout: timeout)
            let elapsed = ContinuousClock.now - started
            let ms = Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
            lastFrameMilliseconds = ms
            log(.received, ELM327.lines(reply).joined(separator: " "), ms: ms)
            return reply
        } catch {
            log(.note, (error as? ELM327.ReplyError)?.message ?? error.localizedDescription)
            throw error
        }
    }

    private func log(_ direction: ConsoleEntry.Direction, _ text: String, ms: Int? = nil) {
        console.append(ConsoleEntry(date: Date(), direction: direction, text: text, milliseconds: ms))
        if console.count > 400 { console.removeFirst(console.count - 400) }
    }

    func clearConsole() { console.removeAll() }

    // MARK: Live data

    private func startPolling() {
        stopPolling()
        lastTick = Date()
        pollTask = Task { [weak self] in
            var cycle = 0
            while !Task.isCancelled {
                guard let self else { return }
                await self.pollOnce(includeVoltage: cycle % 4 == 0)
                cycle += 1
                try? await Task.sleep(for: self.pollInterval)
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func pollOnce(includeVoltage: Bool = true) async {
        if isDemo {
            let now = Date()
            demoDevice.tick(now.timeIntervalSince(lastTick))
            lastTick = now
        }
        for pid in PID.allCases {
            guard !Task.isCancelled, transport != nil else { return }
            do {
                let reply = try await command(pid.command)
                rawReplies[pid.command] = ELM327.lines(reply).joined(separator: " ")
                live.set(pid, try pid.parse(reply))
            } catch ELM327.ReplyError.noData {
                continue        // this car does not support the PID
            } catch {
                lastError = (error as? ELM327.ReplyError)?.message ?? error.localizedDescription
            }
        }
        if includeVoltage, let reply = try? await command("ATRV") {
            rawReplies["ATRV"] = ELM327.lines(reply).joined(separator: " ")
            live.batteryVolts = try? ELM327.voltage(reply)
        }
    }

    // MARK: Trouble codes

    func readCodes() async {
        guard transport != nil else { return }
        isReadingCodes = true
        // Live polling pauses, because the code requests change the adapter's header settings.
        let wasPolling = pollTask != nil
        stopPolling()
        defer {
            isReadingCodes = false
            if wasPolling, transport != nil { startPolling() }
        }
        let isCAN = (protocolName ?? "").contains("15765") || (protocolName ?? "").contains("CAN")
        let scan = isCAN ? await readCodesCAN() : await readCodesLegacy()
        codeScan = scan
        lastError = scan.problems.first
    }

    private func message(_ error: Error) -> String {
        (error as? ELM327.ReplyError)?.message ?? error.localizedDescription
    }

    /// CAN cars: headers on, so every control unit's answer is read on its own and long answers are joined
    /// correctly. Reads the warning light, stored, pending and permanent codes, then asks each unit that
    /// answered for the codes in its own memory (UDS), which also holds faults that do not light the engine lamp.
    private func readCodesCAN() async -> CodeScan {
        var scan = CodeScan()
        var active: [DTC] = [], pending: [DTC] = [], permanent: [DTC] = []
        var modules: [String] = []
        func note(_ ecu: String) { if !modules.contains(ecu) { modules.append(ecu) } }

        do { _ = try await command("ATH1") } catch {
            scan.problems.append("The adapter would not show which unit answered: \(message(error))")
        }

        // Warning light and code count.
        if let reply = try? await command("0101", timeout: .seconds(4)) {
            for msg in ELM327.canMessages(reply) {
                guard let status = ELM327.monitorStatus(payload: msg.payload) else { continue }
                note(msg.ecu)
                scan.milOn = (scan.milOn ?? false) || status.milOn
                scan.reportedCount = (scan.reportedCount ?? 0) + status.count
            }
        }

        for (mode, label) in [(UInt8(0x03), "stored"), (0x07, "pending"), (0x0A, "permanent")] {
            let cmd = String(format: "%02X", mode)
            do {
                let reply = try await command(cmd, timeout: .seconds(5))
                do { try ELM327.checkForError(reply) } catch ELM327.ReplyError.noData { continue }
                let messages = ELM327.canMessages(reply)
                var understood = false
                for msg in messages {
                    guard let codes = ELM327.troubleCodes(payload: msg.payload, mode: mode) else { continue }
                    understood = true
                    note(msg.ecu)
                    let module = ELM327.moduleName(msg.ecu)
                    for code in codes {
                        switch mode {
                        case 0x03: active.append(DTC(code: code, status: .active, module: module))
                        case 0x07: pending.append(DTC(code: code, status: .pending, module: module))
                        default: permanent.append(DTC(code: code, status: .permanent, module: module))
                        }
                    }
                }
                // Mode 0A is optional on older cars, so a refusal there is not a problem.
                if !understood && mode != 0x0A {
                    scan.problems.append("The \(label) codes reply could not be read: \(ELM327.lines(reply).joined(separator: " "))")
                }
            } catch {
                if mode != 0x0A { scan.problems.append("Could not read \(label) codes: \(message(error))") }
            }
        }

        // Each unit's own memory (ISO 14229 ReadDTCInformation, report by status mask).
        for ecu in modules {
            guard let header = ELM327.requestHeader(forResponse: ecu) else { continue }
            guard (try? await command("ATSH" + header)) != nil else { continue }
            guard let reply = try? await command("1902FF", timeout: .seconds(4)) else { continue }
            let module = ELM327.moduleName(ecu)
            for msg in ELM327.canMessages(reply) where msg.ecu == ecu {
                guard let codes = ELM327.udsCodes(payload: msg.payload) else { continue }
                if !scan.extendedModules.contains(module) { scan.extendedModules.append(module) }
                for uds in codes {
                    let known = (active + pending).contains { $0.code == uds.code }
                    guard !known else { continue }
                    let status: DTCStatus = uds.isConfirmed || uds.isFailingNow ? .active : .pending
                    let dtc = DTC(code: uds.code, status: status, module: module, extended: true)
                    if status == .active { active.append(dtc) } else { pending.append(dtc) }
                }
            }
        }
        if !scan.extendedModules.isEmpty || modules.contains(where: { ELM327.requestHeader(forResponse: $0) != nil }) {
            let functional = modules.first?.count == 8 ? "18DB33F1" : "7DF"
            _ = try? await command("ATSH" + functional)
        }

        answeringECUs = modules
        scan.modules = modules.map(ELM327.moduleName)
        if let count = scan.reportedCount, count > active.filter({ !$0.extended }).count {
            scan.problems.append("The car reports \(count) stored code\(count == 1 ? "" : "s") but sent \(active.filter { !$0.extended }.count). Try Read again with the engine off and the ignition on.")
        }
        if (try? await command("ATH0")) == nil {
            scan.problems.append("The adapter did not switch headers back off. Disconnect and connect again.")
        }
        activeCodes = dedupe(active)
        pendingCodes = dedupe(pending)
        permanentCodes = dedupe(permanent)
        return scan
    }

    /// Older protocols (K-line, J1850): headers stay off, as the replies are short and one unit answers.
    private func readCodesLegacy() async -> CodeScan {
        var scan = CodeScan()
        if let reply = try? await command("0101", timeout: .seconds(4)),
           let bytes = try? ELM327.dataBytes(reply, mode: 0x01, pid: 0x01), let a = bytes.first {
            scan.milOn = a & 0x80 != 0
            scan.reportedCount = Int(a & 0x7F)
        }
        do {
            let stored = try ELM327.troubleCodes(try await command("03", timeout: .seconds(5)), mode: 0x03)
            activeCodes = stored.map { DTC(code: $0, status: .active) }
        } catch { scan.problems.append("Could not read stored codes: \(message(error))") }
        do {
            let pending = try ELM327.troubleCodes(try await command("07", timeout: .seconds(5)), mode: 0x07)
            pendingCodes = pending.map { DTC(code: $0, status: .pending) }
        } catch { scan.problems.append("Could not read pending codes: \(message(error))") }
        permanentCodes = []
        if let count = scan.reportedCount, count > activeCodes.count {
            scan.problems.append("The car reports \(count) stored code\(count == 1 ? "" : "s") but sent \(activeCodes.count).")
        }
        return scan
    }

    private func dedupe(_ codes: [DTC]) -> [DTC] {
        var seen = Set<String>()
        return codes.filter { seen.insert($0.code).inserted }
    }

    enum ClearResult: Equatable, Sendable {
        /// Re-read after clearing found nothing.
        case cleared
        /// Some codes came back on the re-read, or a unit refused.
        case partlyCleared(remaining: [String], notes: [String])
        /// Nothing was sent, or the car refused everything.
        case refused(String)

        var message: String {
            switch self {
            case .cleared:
                "Codes cleared and read again: none left. Drive normally for a few days so the car can re-run its self-tests."
            case .partlyCleared(let remaining, let notes):
                (remaining.isEmpty ? "" : "Still stored after clearing: \(remaining.joined(separator: ", ")). A fault that is still there comes straight back, so fix its cause first. ")
                    + notes.joined(separator: " ")
            case .refused(let reason): reason
            }
        }

        var isSuccess: Bool { self == .cleared }
    }

    /// True when the engine is turning. Cars refuse or ignore a clear while it runs.
    var engineRunning: Bool { (live.rpm ?? 0) > 250 }

    /// Clears generic codes (mode 04) and each unit's own fault memory (UDS 14 FF FF FF), then reads
    /// everything again and reports what is left. Only call after the user confirmed the safety dialog.
    func clearCodes() async -> ClearResult {
        guard transport != nil else { return .refused("Not connected.") }
        // Demo Mode simulates an idling engine, so the rule is only enforced on a real car.
        if engineRunning && !isDemo {
            return .refused("The engine is running. Switch it off, turn the ignition back on without starting, then clear again.")
        }
        let wasPolling = pollTask != nil
        stopPolling()
        defer { if wasPolling, transport != nil { startPolling() } }
        var notes: [String] = []
        do {
            let reply = try await command("04", timeout: .seconds(8))
            try ELM327.checkForError(reply)
            let lines = ELM327.lines(reply)
            if !lines.contains(where: { $0.hasPrefix("44") }) {
                notes.append(lines.contains { $0.hasPrefix("7F04") }
                    ? "The engine unit refused the generic clear (\(Self.refusalReason(lines.first { $0.hasPrefix("7F04") } ?? "")))."
                    : "The car did not confirm the generic clear.")
            }
        } catch {
            notes.append("Generic clear failed: \(message(error))")
        }

        // Each unit's own memory needs its own request, sent to that unit.
        let units = answeringECUs.filter { ELM327.requestHeader(forResponse: $0) != nil }
        if !units.isEmpty {
            _ = try? await command("ATH1")
            for ecu in units {
                guard let header = ELM327.requestHeader(forResponse: ecu),
                      (try? await command("ATSH" + header)) != nil,
                      let reply = try? await command("14FFFFFF", timeout: .seconds(6)) else { continue }
                let answer = ELM327.canMessages(reply).first { $0.ecu == ecu }?.payload ?? []
                if answer.first == 0x7F, answer.count >= 3, answer[1] == 0x14 {
                    notes.append("\(ELM327.moduleName(ecu)) refused to clear its own memory (\(Self.refusalReason(String(format: "7F14%02X", answer[2])))).")
                }
            }
            _ = try? await command("ATSH" + (units.first?.count == 8 ? "18DB33F1" : "7DF"))
            _ = try? await command("ATH0")
        }

        await readCodes()
        let remaining = (activeCodes + pendingCodes).map(\.code)
        if remaining.isEmpty && notes.isEmpty { return .cleared }
        if remaining.isEmpty && !notes.isEmpty && codeScan?.isComplete == true { return .cleared }
        return .partlyCleared(remaining: remaining, notes: notes)
    }

    /// Plain English for an ISO 14229 negative response code, from a reply such as "7F0422".
    nonisolated static func refusalReason(_ reply: String) -> String {
        let code = UInt8(reply.suffix(2), radix: 16) ?? 0
        switch code {
        case 0x11, 0x7F: return "not supported by this unit"
        case 0x12: return "this kind of clear is not supported"
        case 0x22: return "conditions not correct, often because the engine is running"
        case 0x31: return "request out of range"
        case 0x33: return "needs the maker's security access"
        default: return String(format: "refusal code %02X", code)
        }
    }

    // MARK: Snapshots

    func watchSnapshot(metric: Bool) -> WatchSnapshot {
        WatchSnapshot(
            source: state.isConnected ? sourceName : state.label,
            isConnected: state.isConnected,
            rpm: live.rpm, coolantC: live.coolantC, batteryVolts: live.batteryVolts,
            activeDTCs: activeCodes.count, usesMetric: metric, updated: Date()
        )
    }
}
