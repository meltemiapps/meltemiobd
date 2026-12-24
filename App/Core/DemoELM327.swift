// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// A simulated ELM327 adapter and car. It answers with the same bytes a real adapter sends,
// so Demo Mode exercises the real parser and the whole app before a dongle arrives.

import Foundation

@MainActor
final class DemoELM327 {
    /// Accelerator position set by the throttle slider, 0–100 %.
    var throttle: Double = 0
    private(set) var rpm: Double = 820
    private(set) var speed: Double = 0
    private(set) var coolant: Double = 64
    private(set) var intake: Double = 24
    private(set) var voltage: Double = 14.2
    private(set) var load: Double = 18
    var activeCodes: [String]
    var pendingCodes: [String]
    /// A fault kept only in the engine unit's own memory (UDS), e.g. one that shows as
    /// "Engine system service required" on the dashboard without lighting the engine lamp.
    var extendedCodes: [String]
    private var clock: Double = 0
    private var headersOn = false
    private var header = "7DF"

    init(activeCodes: [String] = ["P0301", "P0420"], pendingCodes: [String] = ["P0171"], extendedCodes: [String] = ["P2563"]) {
        self.activeCodes = activeCodes
        self.pendingCodes = pendingCodes
        self.extendedCodes = extendedCodes
    }

    /// Advances the simulated engine by `dt` seconds.
    func tick(_ dt: Double) {
        clock += dt
        let t = min(max(throttle, 0), 100)
        let targetRPM = 800 + t * 54 + sin(clock * 3) * 12
        rpm += (targetRPM - rpm) * min(1, dt * 2.5)
        let targetSpeed = t * 1.55
        speed += (targetSpeed - speed) * min(1, dt * 0.6)
        let targetCoolant = 89 + t * 0.06
        coolant += (targetCoolant - coolant) * min(1, dt * 0.05)
        intake = 24 + t * 0.08
        load = 16 + t * 0.78
        voltage = 14.15 + sin(clock * 0.7) * 0.08 - t * 0.002
    }

    /// The reply a real ELM327 (spaces and headers off) gives to `command`, prompt included.
    func respond(to command: String) -> String {
        let cmd = command.uppercased().replacingOccurrences(of: " ", with: "")
        return reply(for: cmd) + "\r\r>"
    }

    private func reply(for cmd: String) -> String {
        if cmd == "ATH1" || cmd == "ATH0" { headersOn = cmd == "ATH1"; return "OK" }
        if cmd.hasPrefix("ATSH") { header = String(cmd.dropFirst(4)); return "OK" }
        if cmd == "ATZ" { headersOn = false; header = "7DF" }
        guard let payload = payload(for: cmd) else { return plainReply(for: cmd) }
        return headersOn ? canFrames(payload) : payload
    }

    /// Engine-unit answers as hex payload, so they can be sent with headers on or off.
    private func payload(for cmd: String) -> String? {
        switch cmd {
        case "0101":
            let mil = activeCodes.isEmpty ? 0 : 0x80
            return String(format: "4101%02X076500", mil | activeCodes.count)
        case "03": return codesReply(mode: 0x43, codes: activeCodes)
        case "07": return codesReply(mode: 0x47, codes: pendingCodes)
        case "0A": return codesReply(mode: 0x4A, codes: [])
        case "14FFFFFF":
            guard header == "7E0" else { return nil }
            activeCodes = []
            pendingCodes = []
            extendedCodes = []
            return "54"
        case "1902FF":
            guard header == "7E0" else { return nil }
            var hex = "5902FF"
            for code in activeCodes { if let (a, b) = DTCDecoder.encode(code) { hex += String(format: "%02X%02X0009", a, b) } }
            for code in pendingCodes { if let (a, b) = DTCDecoder.encode(code) { hex += String(format: "%02X%02X0004", a, b) } }
            for code in extendedCodes { if let (a, b) = DTCDecoder.encode(code) { hex += String(format: "%02X%02X1C08", a, b) } }
            return hex
        default: return nil
        }
    }

    /// ISO 15765-2 frames from the engine unit (7E8), as an ELM327 prints them with headers on and spaces off.
    private func canFrames(_ payloadHex: String) -> String {
        let bytes = ELM327.bytes(fromHex: payloadHex) ?? []
        func pad(_ frame: [UInt8]) -> String {
            "7E8" + (frame + Array(repeating: 0x00, count: max(0, 8 - frame.count))).map { String(format: "%02X", $0) }.joined()
        }
        if bytes.count <= 7 { return pad([UInt8(bytes.count)] + bytes) }
        var frames = [pad([0x10 | UInt8(bytes.count >> 8), UInt8(bytes.count & 0xFF)] + bytes.prefix(6))]
        var rest = Array(bytes.dropFirst(6))
        var index: UInt8 = 1
        while !rest.isEmpty {
            frames.append(pad([0x20 | index] + rest.prefix(7)))
            rest = Array(rest.dropFirst(7))
            index = (index + 1) & 0x0F
        }
        return frames.joined(separator: "\r")
    }

    private func plainReply(for cmd: String) -> String {
        switch cmd {
        case "ATZ", "ATI": return "\r\rELM327 v1.5"
        case "ATRV": return String(format: "%.1fV", voltage)
        case "ATDP": return "AUTO, ISO 15765-4 (CAN 11/500)"
        case "ATDPN": return "A6"
        case "0100": return "4100BE3FA813"
        case "04":
            activeCodes = []
            pendingCodes = []
            return "44"     // the generic clear leaves the unit's own memory alone, as real cars do
        default:
            if cmd.hasPrefix("AT") { return "OK" }
            if cmd.hasPrefix("01"), let pid = PID(rawValue: String(cmd.dropFirst(2))) {
                return "41" + pid.rawValue + encode(pid)
            }
            return "NO DATA"
        }
    }

    private func encode(_ pid: PID) -> String {
        func byte(_ value: Double) -> String { String(format: "%02X", Int(min(max(value, 0), 255).rounded())) }
        switch pid {
        case .rpm:
            let raw = Int((rpm * 4).rounded())
            return String(format: "%02X%02X", (raw >> 8) & 0xFF, raw & 0xFF)
        case .speed: return byte(speed)
        case .coolantTemp: return byte(coolant + 40)
        case .intakeAirTemp: return byte(intake + 40)
        case .throttle: return byte(max(throttle, 12) * 255 / 100)
        case .engineLoad: return byte(load * 255 / 100)
        }
    }

    /// CAN-style reply: mode byte, code count, then two bytes per code.
    private func codesReply(mode: UInt8, codes: [String]) -> String {
        var hex = String(format: "%02X%02X", mode, codes.count)
        for code in codes {
            if let (a, b) = DTCDecoder.encode(code) { hex += String(format: "%02X%02X", a, b) }
        }
        return hex
    }
}
