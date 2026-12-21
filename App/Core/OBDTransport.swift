// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import Foundation

/// Something that carries one ELM327 command and returns its full reply, up to the `>` prompt.
@MainActor
protocol OBDTransport: AnyObject {
    var displayName: String { get }
    func send(_ command: String, timeout: Duration) async throws -> String
}

/// Transport for Demo Mode: the simulated adapter, with a short delay like a real BLE round trip.
@MainActor
final class DemoTransport: OBDTransport {
    let device: DemoELM327
    var latency: Duration
    let displayName = "Demo"

    init(device: DemoELM327 = DemoELM327(), latency: Duration = .milliseconds(30)) {
        self.device = device
        self.latency = latency
    }

    func send(_ command: String, timeout: Duration) async throws -> String {
        if latency > .zero { try await Task.sleep(for: latency) }
        return device.respond(to: command)
    }
}
