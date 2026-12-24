// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

struct DashboardView: View {
    @Environment(OBDManager.self) private var obd
    @AppStorage(AppDefaults.proMode) private var proMode = false
    @AppStorage(AppDefaults.useMetric) private var metric = true
    @AppStorage(AppDefaults.demoMode) private var demoMode = AppDefaults.isSimulator

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        Screen(title: "Dashboard") {
            header
            Picker("Level", selection: $proMode) {
                Text("Beginner").tag(false)
                Text("Pro").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("levelPicker")

            if !obd.state.isConnected { ConnectCard() }

            LazyVGrid(columns: columns, spacing: 12) {
                GaugeView(title: proMode ? "RPM" : "Engine speed", value: obd.live.rpm, range: 0...7000,
                          text: obd.live.rpm.map { "\(Int($0))" } ?? "--", unit: "rpm", health: obd.live.rpmHealth, identifier: "gauge.rpm")
                GaugeView(title: proMode ? "Speed" : "Road speed", value: obd.live.speedKmh, range: 0...220,
                          text: Units.speed(obd.live.speedKmh, metric: metric), unit: Units.speedUnit(metric: metric),
                          health: obd.live.speedKmh == nil ? .unknown : .good, identifier: "gauge.speed")
                GaugeView(title: proMode ? "Coolant" : "Engine temperature", value: obd.live.coolantC, range: 40...130,
                          text: Units.temperature(obd.live.coolantC, metric: metric), unit: Units.temperatureUnit(metric: metric),
                          health: obd.live.coolantHealth, identifier: "gauge.coolant")
                GaugeView(title: "Battery", value: obd.live.batteryVolts, range: 10...16,
                          text: obd.live.batteryVolts.map { String(format: "%.1f", $0) } ?? "--", unit: "V",
                          health: obd.live.batteryHealth, identifier: "gauge.battery")
            }

            if obd.isDemo { throttleCard }
            if proMode { ProPanel() } else { HealthSummary() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            LogoMark(size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("MeltemiOBD").font(.title2.weight(.bold))
                Text(proMode ? "Pro diagnostics" : "Your car at a glance").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            ConnectionPill(state: obd.state, isDemo: obd.isDemo)
        }
    }

    private var throttleCard: some View {
        @Bindable var obd = obd
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Demo throttle", systemImage: "pedal.accelerator")
                    .font(.headline)
                Spacer()
                Text("\(Int(obd.demoThrottle)) %").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: $obd.demoThrottle, in: 0...100)
                .accessibilityIdentifier("throttleSlider")
            Text("Demo Mode simulates a car so you can explore before your adapter arrives. Turn it off in Settings.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .glassCard()
    }
}

/// Shown when nothing is connected: scan for BLE adapters or start Demo Mode.
struct ConnectCard: View {
    @Environment(OBDManager.self) private var obd
    @AppStorage(AppDefaults.demoMode) private var demoMode = AppDefaults.isSimulator

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Connect your adapter", systemImage: "antenna.radiowaves.left.and.right")
                .font(.headline)
            Text("Plug the Bluetooth LE adapter into the OBD-II port, turn the ignition on, then search. No pairing in iOS Settings is needed.")
                .font(.subheadline).foregroundStyle(.secondary)
            if case .failed(let message) = obd.state {
                Label(message, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Aegean.caution)
            }
            HStack {
                if obd.state == .scanning {
                    Button("Stop", systemImage: "stop.circle") { obd.stopScan() }
                    ProgressView().padding(.leading, 4)
                } else {
                    Button("Search for adapters", systemImage: "magnifyingglass") { obd.startScan() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("scanButton")
                }
                Spacer()
                Button("Try Demo") { demoMode = true; Task { await obd.startDemo() } }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("demoButton")
            }
            ForEach(obd.discovered) { adapter in
                Button { obd.connect(to: adapter) } label: {
                    HStack {
                        Image(systemName: adapter.likelyOBD ? "cable.connector" : "dot.radiowaves.left.and.right")
                        VStack(alignment: .leading) {
                            Text(adapter.name).font(.body.weight(.medium))
                            Text(adapter.likelyOBD ? "Likely OBD adapter" : "Other Bluetooth device").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(adapter.rssi) dBm").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            if obd.state == .scanning || !obd.discovered.isEmpty {
                Text(obd.bluetoothStatus).font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }
}

/// Beginner mode: plain-English health and what to do.
struct HealthSummary: View {
    @Environment(OBDManager.self) private var obd

    private var items: [(Health, String, String)] {
        var list: [(Health, String, String)] = []
        let live = obd.live
        switch live.coolantHealth {
        case .critical: list.append((.critical, "Engine is overheating", "Stop somewhere safe and switch off. Do not open the coolant cap while hot."))
        case .caution: list.append((.caution, "Engine running hot", "Ease off and watch the temperature. Check the coolant level when cool."))
        default: break
        }
        switch live.batteryHealth {
        case .critical: list.append((.critical, "Battery or charging problem", "Have the battery and alternator tested soon."))
        case .caution: list.append((.caution, "Battery voltage a little off", "Check again with the engine running. 13.7–14.7 V is normal while charging."))
        default: break
        }
        if !obd.activeCodes.isEmpty {
            let count = obd.activeCodes.count
            list.append((.caution, count == 1 ? "1 fault code stored" : "\(count) fault codes stored", "Open the Faults tab to see what they mean and what to do."))
        }
        if let scan = obd.codeScan {
            if scan.milOn == true && obd.activeCodes.isEmpty {
                list.append((.caution, "Engine warning light is on", "The car reports the light but sent no code. Open Faults and tap Read again."))
            }
            if !scan.isComplete {
                list.append((.caution, "Fault check incomplete", scan.problems.first ?? "Some requests failed. Open Faults for details."))
            }
        }
        if obd.state.isConnected, obd.activeCodes.isEmpty, obd.codeScan?.isComplete == true, obd.codeScan?.milOn != true {
            list.append((.good, "No engine fault codes", "OBD-II reads the engine and emissions units only. ABS, airbag, lighting and driver-assist warnings on your dashboard are not visible to it."))
        }
        if obd.state.isConnected, obd.codeScan == nil, !obd.isReadingCodes {
            list.append((.caution, "Fault codes not read yet", "Open Faults and tap Read again."))
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Health check").font(.headline)
            if items.isEmpty {
                Text("Connect an adapter or try Demo Mode to see your car's health.").foregroundStyle(.secondary)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.0.symbol).foregroundStyle(item.0.color).font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.1).font(.subheadline.weight(.semibold))
                        Text(item.2).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .glassCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthSummary")
    }
}

/// Pro mode: protocol, timing, raw replies and the AT console.
struct ProPanel: View {
    @Environment(OBDManager.self) private var obd
    @AppStorage(AppDefaults.useMetric) private var metric = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Protocol").font(.headline)
                Spacer()
                Badge(text: obd.protocolName ?? "—", color: Aegean.foam, symbol: "point.3.connected.trianglepath.dotted")
                    .accessibilityIdentifier("protocolBadge")
            }
            HStack {
                Text("Adapter").foregroundStyle(.secondary)
                Spacer()
                Text(obd.adapterVersion ?? "—").font(.callout.monospaced())
            }
            HStack {
                Text("Last frame").foregroundStyle(.secondary)
                Spacer()
                Text(obd.lastFrameMilliseconds.map { "\($0) ms" } ?? "—").font(.callout.monospaced())
            }
            Divider().overlay(Aegean.hairline)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Text("Request").font(.caption.weight(.semibold))
                    Text("Reply").font(.caption.weight(.semibold))
                    Text("Value").font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)
                ForEach(PID.allCases) { pid in
                    GridRow {
                        Text(pid.command).font(.caption.monospaced())
                        Text(obd.rawReplies[pid.command] ?? "—").font(.caption.monospaced()).lineLimit(1)
                        Text(value(pid)).font(.caption.monospaced())
                    }
                }
                GridRow {
                    Text("ATRV").font(.caption.monospaced())
                    Text(obd.rawReplies["ATRV"] ?? "—").font(.caption.monospaced())
                    Text(obd.live.batteryVolts.map { String(format: "%.1f V", $0) } ?? "—").font(.caption.monospaced())
                }
            }
            NavigationLink {
                ConsoleView()
            } label: {
                Label("ELM327 console", systemImage: "terminal")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("consoleLink")
        }
        .glassCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("proPanel")
    }

    private func value(_ pid: PID) -> String {
        let live = obd.live
        switch pid {
        case .rpm: return live.rpm.map { "\(Int($0)) rpm" } ?? "—"
        case .speed: return live.speedKmh == nil ? "—" : "\(Units.speed(live.speedKmh, metric: metric)) \(Units.speedUnit(metric: metric))"
        case .coolantTemp: return live.coolantC == nil ? "—" : "\(Units.temperature(live.coolantC, metric: metric))\(Units.temperatureUnit(metric: metric))"
        case .intakeAirTemp: return live.intakeAirC == nil ? "—" : "\(Units.temperature(live.intakeAirC, metric: metric))\(Units.temperatureUnit(metric: metric))"
        case .throttle: return live.throttlePercent.map { String(format: "%.0f %%", $0) } ?? "—"
        case .engineLoad: return live.engineLoadPercent.map { String(format: "%.0f %%", $0) } ?? "—"
        }
    }
}

struct ConsoleView: View {
    @Environment(OBDManager.self) private var obd
    @State private var command = ""
    @State private var note: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List(obd.console) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(entry.direction.rawValue).foregroundStyle(entry.direction == .sent ? Aegean.foam : .secondary)
                        Text(entry.text).textSelection(.enabled)
                        Spacer()
                        if let ms = entry.milliseconds { Text("\(ms) ms").foregroundStyle(.secondary) }
                    }
                    .font(.caption.monospaced())
                    .listRowBackground(Color.clear)
                    .id(entry.id)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onChange(of: obd.console.count) {
                    if let last = obd.console.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                if let note { Text(note).font(.caption).foregroundStyle(Aegean.caution) }
                HStack {
                    TextField("AT or OBD command, e.g. ATDP or 0105", text: $command)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(send)
                        .accessibilityIdentifier("consoleField")
                    Button("Send", action: send).buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .background(.ultraThinMaterial)
        }
        .background(AegeanBackground())
        .navigationTitle("Console")
        .toolbar {
            Button("Clear", systemImage: "trash") { obd.clearConsole() }
        }
    }

    private func send() {
        let text = command.trimmingCharacters(in: .whitespaces).uppercased()
        guard !text.isEmpty else { return }
        if text == "04" {
            note = "Clearing codes is only available from the Faults tab, with its safety check."
            return
        }
        note = nil
        command = ""
        Task { _ = try? await obd.command(text) }
    }
}
