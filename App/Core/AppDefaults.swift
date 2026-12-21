// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import Foundation

/// Preference keys. Everything stays in this device's UserDefaults.
enum AppDefaults {
    static let demoMode = "demoMode"
    static let proMode = "proMode"
    static let useMetric = "useMetric"

    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    static var isUITesting: Bool { ProcessInfo.processInfo.arguments.contains("-UITesting") }

    @MainActor private static var registered = false

    /// Runs once per launch, even though SwiftUI may create the app's state objects more than once.
    @MainActor static func register() {
        guard !registered else { return }
        registered = true
        let metric = Locale.current.measurementSystem != .us
        UserDefaults.standard.register(defaults: [demoMode: isSimulator, proMode: false, useMetric: metric])
        if isUITesting {
            UserDefaults.standard.set(true, forKey: demoMode)
            UserDefaults.standard.set(false, forKey: proMode)
            UserDefaults.standard.set(true, forKey: useMetric)
        }
    }
}

/// Unit conversion and formatting. Values are kept in metric internally.
enum Units {
    static func speed(_ kmh: Double?, metric: Bool) -> String {
        guard let kmh else { return "--" }
        return metric ? "\(Int(kmh.rounded()))" : "\(Int((kmh * 0.621371).rounded()))"
    }

    static func speedUnit(metric: Bool) -> String { metric ? "km/h" : "mph" }

    static func temperature(_ celsius: Double?, metric: Bool) -> String {
        guard let celsius else { return "--" }
        return metric ? "\(Int(celsius.rounded()))" : "\(Int((celsius * 9 / 5 + 32).rounded()))"
    }

    static func temperatureUnit(metric: Bool) -> String { metric ? "°C" : "°F" }

    static func fahrenheit(_ celsius: Double) -> Double { celsius * 9 / 5 + 32 }
    static func mph(_ kmh: Double) -> Double { kmh * 0.621371 }
}
