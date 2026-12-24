// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Diagnostic trouble codes: decoding the two raw bytes and a plain-English library of common codes.

import Foundation

enum DTCDecoder {
    /// Two bytes to a code such as "P0301". The empty pair 0000 is padding and returns nil.
    static func decode(_ a: UInt8, _ b: UInt8) -> String? {
        if a == 0 && b == 0 { return nil }
        let system = ["P", "C", "B", "U"][Int(a >> 6)]
        let first = (a >> 4) & 0x03
        return system + String(first) + String(format: "%X%02X", a & 0x0F, b)
    }

    /// The reverse, used by Demo Mode to build realistic replies.
    static func encode(_ code: String) -> (UInt8, UInt8)? {
        guard code.count == 5, let systemIndex = ["P", "C", "B", "U"].firstIndex(of: String(code.prefix(1))),
              let digits = UInt16(code.dropFirst(), radix: 16), digits <= 0x3FFF else { return nil }
        let value = UInt16(systemIndex) << 14 | digits
        return (UInt8(value >> 8), UInt8(value & 0xFF))
    }
}

enum DTCStatus: String, Codable, Sendable {
    /// Stored (mode 03, or confirmed in the unit's own memory).
    case active
    /// Seen once (mode 07).
    case pending
    /// Kept by the car until it proves the repair (mode 0A). Cannot be cleared by a scan tool.
    case permanent
}

struct DTC: Codable, Hashable, Identifiable, Sendable {
    let code: String
    let status: DTCStatus
    /// The control unit that reported it, e.g. "Engine (7E8)", when known.
    var module: String? = nil
    /// True when it was found only by the unit's extended (UDS) memory, not by generic OBD-II.
    var extended: Bool = false
    var id: String { status.rawValue + code + (module ?? "") }
    var info: DTCInfo { DTCLibrary.info(for: code) }
}

/// What the last fault check covered and what went wrong, so the app never calls a partial check "normal".
struct CodeScan: Equatable, Sendable {
    var date = Date()
    /// Control units that answered, e.g. ["Engine (7E8)", "Transmission (7E9)"].
    var modules: [String] = []
    /// Engine warning light, from mode 01 PID 01. Nil when the car did not say.
    var milOn: Bool?
    /// Number of stored emissions codes the car reports in PID 01.
    var reportedCount: Int?
    /// Units that also answered the extended (UDS) code request.
    var extendedModules: [String] = []
    /// Steps that failed, in plain English.
    var problems: [String] = []

    var isComplete: Bool { problems.isEmpty }
}

enum Severity: String, Codable, Sendable, CaseIterable {
    case low, moderate, high

    var health: Health {
        switch self {
        case .low: .good
        case .moderate: .caution
        case .high: .critical
        }
    }

    var label: String {
        switch self {
        case .low: "Low"
        case .moderate: "Moderate"
        case .high: "High"
        }
    }
}

struct DTCInfo: Equatable, Sendable {
    let title: String
    let severity: Severity
    let guidance: String
}

enum DTCLibrary {
    static func info(for code: String) -> DTCInfo {
        if let known = known[code] { return known }
        return generic(for: code)
    }

    static func systemName(for code: String) -> String {
        switch code.first {
        case "P": "Powertrain (engine and gearbox)"
        case "C": "Chassis (brakes, steering, suspension)"
        case "B": "Body (airbags, lights, comfort)"
        case "U": "Network (communication between modules)"
        default: "Unknown system"
        }
    }

    /// Category text for codes not in the library, from the SAE J2012 sub-system digit.
    static func generic(for code: String) -> DTCInfo {
        let chars = Array(code)
        guard chars.count == 5 else {
            return DTCInfo(title: "Unrecognised code", severity: .moderate, guidance: "Check the code with a workshop manual for your car.")
        }
        let manufacturer = chars[1] == "1" || chars[1] == "3"
        let prefix = manufacturer ? "Manufacturer-specific " : ""
        if chars[0] == "P" {
            let area: String
            switch chars[2] {
            case "0", "1", "2": area = "fuel and air metering"
            case "3": area = "ignition system or misfire"
            case "4": area = "emission controls"
            case "5": area = "vehicle speed, idle control or auxiliary inputs"
            case "6": area = "engine computer or its outputs"
            case "7", "8", "9": area = "transmission"
            default: area = "hybrid or propulsion system"
            }
            return DTCInfo(
                title: prefix.isEmpty ? "Generic fault in \(area)" : "\(prefix)fault in \(area)",
                severity: chars[2] == "3" ? .high : .moderate,
                guidance: "Note the code and any freeze-frame data, check the related wiring and connectors, then look the code up for your make and model."
            )
        }
        return DTCInfo(
            title: "\(prefix)\(systemName(for: code)) fault",
            severity: chars[0] == "B" ? .low : .moderate,
            guidance: "This system may need a manufacturer-level scan tool. Have it checked if a warning light is on."
        )
    }

    static let known: [String: DTCInfo] = [
        "P0100": .init(title: "Mass air flow sensor circuit fault", severity: .moderate, guidance: "Check the MAF plug and wiring, and for air leaks after the sensor. Clean the sensor with MAF cleaner only."),
        "P0101": .init(title: "Mass air flow sensor range or performance", severity: .moderate, guidance: "Often a dirty MAF sensor or an intake leak. Inspect the air filter and intake hoses."),
        "P0113": .init(title: "Intake air temperature sensor reads high", severity: .low, guidance: "Usually an unplugged or broken sensor connector."),
        "P0117": .init(title: "Coolant temperature sensor reads low", severity: .moderate, guidance: "Check the sensor connector. A faulty sensor can affect starting and fuel economy."),
        "P0118": .init(title: "Coolant temperature sensor reads high", severity: .moderate, guidance: "Check the sensor wiring for an open circuit. Confirm the real temperature before driving far."),
        "P0128": .init(title: "Engine is warming up too slowly", severity: .low, guidance: "Most often a thermostat stuck open. Fuel economy and heater output will suffer."),
        "P0130": .init(title: "Oxygen sensor circuit (bank 1, sensor 1)", severity: .moderate, guidance: "Check the front oxygen sensor's wiring and heater fuse."),
        "P0171": .init(title: "Engine running lean (bank 1)", severity: .moderate, guidance: "Too much air or too little fuel. Look for vacuum leaks, a dirty MAF sensor or weak fuel pressure."),
        "P0172": .init(title: "Engine running rich (bank 1)", severity: .moderate, guidance: "Too much fuel. Check for leaking injectors, a stuck purge valve or a faulty sensor."),
        "P0174": .init(title: "Engine running lean (bank 2)", severity: .moderate, guidance: "As P0171, on the other bank. Both together usually point to a shared air leak or fuel supply."),
        "P0300": .init(title: "Random or multiple cylinder misfire", severity: .high, guidance: "Avoid hard driving. A flashing engine light means stop soon: unburnt fuel can destroy the catalytic converter. Check plugs, coils and fuel."),
        "P0301": .init(title: "Cylinder 1 misfire", severity: .high, guidance: "Swap cylinder 1's coil with a neighbour. If the misfire moves, replace the coil; if not, check the plug and injector."),
        "P0302": .init(title: "Cylinder 2 misfire", severity: .high, guidance: "Swap cylinder 2's coil with a neighbour to find whether the coil or the plug is at fault."),
        "P0303": .init(title: "Cylinder 3 misfire", severity: .high, guidance: "Swap cylinder 3's coil with a neighbour to find whether the coil or the plug is at fault."),
        "P0304": .init(title: "Cylinder 4 misfire", severity: .high, guidance: "Swap cylinder 4's coil with a neighbour to find whether the coil or the plug is at fault."),
        "P0335": .init(title: "Crankshaft position sensor circuit", severity: .high, guidance: "The engine may stall or not start. Check the sensor and its connector."),
        "P0340": .init(title: "Camshaft position sensor circuit", severity: .moderate, guidance: "Check the sensor and wiring. Can cause long cranking or limp mode."),
        "P0401": .init(title: "Exhaust gas recirculation flow too low", severity: .moderate, guidance: "The EGR valve or passages are likely clogged with carbon."),
        "P0420": .init(title: "Catalytic converter efficiency below threshold (bank 1)", severity: .moderate, guidance: "Rule out exhaust leaks and oxygen sensor faults before replacing the catalyst. Will fail emissions tests."),
        "P0430": .init(title: "Catalytic converter efficiency below threshold (bank 2)", severity: .moderate, guidance: "As P0420, on the other bank."),
        "P0440": .init(title: "Evaporative emission system fault", severity: .low, guidance: "Start with the fuel cap: check its seal and that it clicks shut."),
        "P0442": .init(title: "Small evaporative emission leak", severity: .low, guidance: "Usually the fuel cap or a cracked EVAP hose."),
        "P0455": .init(title: "Large evaporative emission leak", severity: .low, guidance: "Check the fuel cap is fitted, then the EVAP hoses and purge valve."),
        "P0500": .init(title: "Vehicle speed sensor fault", severity: .moderate, guidance: "The speedometer, ABS or gear changes may misbehave. Check the sensor and wiring."),
        "P0505": .init(title: "Idle control system fault", severity: .low, guidance: "Clean the throttle body and idle valve; check for air leaks."),
        "P0562": .init(title: "System voltage low", severity: .moderate, guidance: "Test the battery and the alternator's charging voltage (13.7–14.7 V with the engine running)."),
        "P0563": .init(title: "System voltage high", severity: .moderate, guidance: "The alternator may be overcharging. Have the regulator checked."),
        "P0600": .init(title: "Engine computer communication fault", severity: .high, guidance: "Needs professional diagnosis. Check the battery and earth connections first."),
        "P0700": .init(title: "Transmission control system fault", severity: .moderate, guidance: "The gearbox computer stored its own code. A scan tool that reads the transmission module can show it."),
        "P0218": .init(title: "Transmission fluid over temperature", severity: .high, guidance: "Stop and let the gearbox cool. Check the fluid level and condition, and the cooler for blockage."),
        "P0520": .init(title: "Engine oil pressure sensor circuit", severity: .moderate, guidance: "Check the oil level first, then the pressure sensor and its plug. Confirm real pressure with a gauge if in doubt."),
        "P0524": .init(title: "Engine oil pressure too low", severity: .high, guidance: "Stop the engine and check the oil level. Do not drive on low oil pressure: it can wreck the engine."),
        "P250F": .init(title: "Engine oil level too low", severity: .high, guidance: "Check the dipstick on level ground with the engine off and top up with the oil your handbook specifies. Look for leaks."),
        "P252F": .init(title: "Engine oil level too high", severity: .moderate, guidance: "Check the dipstick on level ground, engine off and cold. If above MAX, drain the excess. On diesels, a rising level can mean fuel in the oil from particulate filter regeneration, so change the oil. If the level is right, the oil level sensor or its wiring may be at fault. The code returns until the level is correct."),
        "P2563": .init(title: "Turbocharger boost control position sensor range or performance", severity: .moderate, guidance: "Check the vacuum lines and the actuator linkage on the turbo, then the position sensor and its plug."),
        "P2783": .init(title: "Torque converter temperature too high", severity: .high, guidance: "The gearbox is overheating. Avoid towing and hard driving, check the transmission fluid level and condition, and have the cooler and torque converter clutch checked. It returns until the cause is fixed."),
        "P2002": .init(title: "Diesel particulate filter efficiency below threshold", severity: .moderate, guidance: "A long motorway drive may let the DPF regenerate. If the warning stays on, see a specialist."),
        "P242F": .init(title: "Diesel particulate filter ash restriction", severity: .high, guidance: "The DPF is full of ash and needs cleaning or replacing by a specialist."),
        "U0100": .init(title: "Lost communication with the engine computer", severity: .high, guidance: "Check the battery, fuses and the engine computer's connectors. Needs professional help if it returns."),
        "U0121": .init(title: "Lost communication with the ABS module", severity: .high, guidance: "ABS may be disabled. Drive carefully and have the brakes system checked."),
        "C0035": .init(title: "Left front wheel speed sensor circuit", severity: .moderate, guidance: "ABS and traction control may be off. Check the sensor and its cable at the wheel."),
        "B0001": .init(title: "Driver frontal airbag circuit", severity: .high, guidance: "The airbag may not deploy. Do not probe airbag wiring yourself; see a qualified technician."),
    ]
}
