// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// What the iPhone sends to the Apple Watch over WatchConnectivity. It travels phone-to-watch only; nothing leaves the user's devices.

import Foundation

struct WatchSnapshot: Codable, Equatable, Sendable {
    var source: String
    var isConnected: Bool
    var rpm: Double?
    var coolantC: Double?
    var batteryVolts: Double?
    var activeDTCs: Int
    var usesMetric: Bool
    var updated: Date

    static let key = "snapshot"

    static let placeholder = WatchSnapshot(
        source: "Not connected", isConnected: false, rpm: nil, coolantC: nil,
        batteryVolts: nil, activeDTCs: 0, usesMetric: true, updated: .distantPast
    )

    func encoded() -> Data? { try? JSONEncoder().encode(self) }

    static func decode(_ data: Data?) -> WatchSnapshot? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(WatchSnapshot.self, from: data)
    }

    /// Coolant in the user's unit.
    var coolantText: String {
        guard let coolantC else { return "--" }
        return usesMetric ? "\(Int(coolantC.rounded()))°C" : "\(Int((coolantC * 9 / 5 + 32).rounded()))°F"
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
}
