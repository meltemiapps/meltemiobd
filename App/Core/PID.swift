// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Mode 01 parameter IDs read by the dashboard, with the SAE J1979 formulas.

import Foundation

enum PID: String, CaseIterable, Codable, Sendable, Identifiable {
    case engineLoad = "04"
    case coolantTemp = "05"
    case rpm = "0C"
    case speed = "0D"
    case intakeAirTemp = "0F"
    case throttle = "11"

    var id: String { rawValue }
    var code: UInt8 { UInt8(rawValue, radix: 16) ?? 0 }
    var command: String { "01" + rawValue }

    /// Number of data bytes in the reply.
    var byteCount: Int { self == .rpm ? 2 : 1 }

    /// Applies the J1979 formula. Returns nil when the reply is too short.
    func value(from bytes: [UInt8]) -> Double? {
        guard bytes.count >= byteCount else { return nil }
        let a = Double(bytes[0])
        switch self {
        case .rpm: return (a * 256 + Double(bytes[1])) / 4
        case .speed: return a
        case .coolantTemp, .intakeAirTemp: return a - 40
        case .engineLoad, .throttle: return a * 100 / 255
        }
    }

    /// Reads a full ELM327 reply into a value.
    func parse(_ raw: String) throws -> Double {
        let data = try ELM327.dataBytes(raw, mode: 0x01, pid: code)
        guard let value = value(from: data) else {
            throw ELM327.ReplyError.malformed(raw)
        }
        return value
    }

    var plainName: String {
        switch self {
        case .engineLoad: "How hard the engine works"
        case .coolantTemp: "Engine temperature"
        case .rpm: "Engine speed"
        case .speed: "Road speed"
        case .intakeAirTemp: "Air going into the engine"
        case .throttle: "Accelerator"
        }
    }

    var proName: String {
        switch self {
        case .engineLoad: "Calculated engine load"
        case .coolantTemp: "Engine coolant temperature"
        case .rpm: "Engine RPM"
        case .speed: "Vehicle speed"
        case .intakeAirTemp: "Intake air temperature"
        case .throttle: "Absolute throttle position"
        }
    }

    var formula: String {
        switch self {
        case .rpm: "((A×256)+B)/4"
        case .speed: "A"
        case .coolantTemp, .intakeAirTemp: "A−40"
        case .engineLoad, .throttle: "A×100/255"
        }
    }
}
