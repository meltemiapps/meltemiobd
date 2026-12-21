// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Receives live status from the iPhone. The last status is kept on the watch only.

import Foundation
import Observation
import WatchConnectivity

@MainActor
@Observable
final class WatchStore: NSObject {
    private(set) var snapshot: WatchSnapshot
    private static let storageKey = "lastSnapshot"

    override init() {
        snapshot = WatchSnapshot.decode(UserDefaults.standard.data(forKey: Self.storageKey)) ?? .placeholder
        super.init()
        // Sample data for screenshots and demos, only when launched with -DemoSnapshot.
        if ProcessInfo.processInfo.arguments.contains("-DemoSnapshot") {
            snapshot = WatchSnapshot(source: "Demo car", isConnected: true, rpm: 2140, coolantC: 89, batteryVolts: 14.1, activeDTCs: 2, usesMetric: true, updated: Date())
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        if let latest = WatchSnapshot.decode(WCSession.default.receivedApplicationContext[WatchSnapshot.key] as? Data) {
            apply(latest)
        }
    }

    func apply(_ new: WatchSnapshot) {
        snapshot = new
        UserDefaults.standard.set(new.encoded(), forKey: Self.storageKey)
    }

    /// Recent means the iPhone updated within the last minute.
    var isFresh: Bool { Date().timeIntervalSince(snapshot.updated) < 60 }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let snapshot = WatchSnapshot.decode(applicationContext[WatchSnapshot.key] as? Data) else { return }
        Task { @MainActor in self.apply(snapshot) }
    }
}
