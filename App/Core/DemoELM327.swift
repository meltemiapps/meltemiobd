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
    private var clock: Double = 0

    init(activeCodes: [String] = ["P0301", "P0420"], pendingCodes: [String] = ["P0171"]) {
        self.activeCodes = activeCodes
        self.pendingCodes = pendingCodes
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
        switch cmd {
        case "ATZ", "ATI": return "\r\rELM327 v1.5"
        case "ATRV": return String(format: "%.1fV", voltage)
        case "ATDP": return "AUTO, ISO 15765-4 (CAN 11/500)"
        case "ATDPN": return "A6"
        case "0100": return "4100BE3FA813"
        case "03": return codesReply(mode: 0x43, codes: activeCodes)
        case "07": return codesReply(mode: 0x47, codes: pendingCodes)
        case "04":
            activeCodes = []
            pendingCodes = []
            return "44"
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
