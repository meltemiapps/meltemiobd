// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Sends live status to the paired Apple Watch over WatchConnectivity (device to device, never the internet).

import Foundation
import WatchConnectivity

@MainActor
final class PhoneConnectivity: NSObject {
    private var lastSent: WatchSnapshot?
    private var lastSentAt = Date.distantPast

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Sends at most once a second, and only when something changed.
    func push(_ snapshot: WatchSnapshot) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        var comparable = snapshot
        comparable.updated = lastSent?.updated ?? snapshot.updated
        if comparable == lastSent, Date().timeIntervalSince(lastSentAt) < 10 { return }
        guard Date().timeIntervalSince(lastSentAt) >= 1, let data = snapshot.encoded() else { return }
        try? session.updateApplicationContext([WatchSnapshot.key: data])
        lastSent = snapshot
        lastSentAt = Date()
    }
}

extension PhoneConnectivity: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
