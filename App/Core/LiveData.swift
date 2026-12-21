// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import Foundation

/// The latest live readings, always in metric units.
struct LiveData: Codable, Equatable, Sendable {
    var rpm: Double?
    var speedKmh: Double?
    var coolantC: Double?
    var throttlePercent: Double?
    var engineLoadPercent: Double?
    var intakeAirC: Double?
    var batteryVolts: Double?

    mutating func set(_ pid: PID, _ value: Double) {
        switch pid {
        case .rpm: rpm = value
        case .speed: speedKmh = value
        case .coolantTemp: coolantC = value
        case .throttle: throttlePercent = value
        case .engineLoad: engineLoadPercent = value
        case .intakeAirTemp: intakeAirC = value
        }
    }

    var coolantHealth: Health {
        guard let coolantC else { return .unknown }
        if coolantC >= 110 { return .critical }
        if coolantC >= 103 { return .caution }
        return .good
    }

    var batteryHealth: Health {
        guard let batteryVolts else { return .unknown }
        if batteryVolts < 11.8 || batteryVolts > 15.2 { return .critical }
        if batteryVolts < 12.3 || batteryVolts > 14.8 { return .caution }
        return .good
    }

    var rpmHealth: Health {
        guard let rpm else { return .unknown }
        return rpm > 6000 ? .caution : .good
    }
}

struct ConsoleEntry: Identifiable, Equatable, Sendable {
    enum Direction: String, Sendable { case sent = "→", received = "←", note = "•" }
    let id = UUID()
    let date: Date
    let direction: Direction
    let text: String
    var milliseconds: Int?
}
