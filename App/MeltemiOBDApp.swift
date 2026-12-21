// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

@main
struct MeltemiOBDApp: App {
    @State private var obd = OBDManager()
    @State private var reminders = ReminderStore()
    @State private var watchLink = PhoneConnectivity()
    @AppStorage(AppDefaults.demoMode) private var demoMode = AppDefaults.isSimulator
    @AppStorage(AppDefaults.useMetric) private var useMetric = true

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(obd)
                .environment(reminders)
                .preferredColorScheme(.dark)
                .tint(Aegean.foam)
                .task {
                    watchLink.activate()
                    if demoMode { await obd.startDemo() }
                }
                .task {
                    while !Task.isCancelled {
                        watchLink.push(obd.watchSnapshot(metric: useMetric))
                        try? await Task.sleep(for: .seconds(1))
                    }
                }
                .onChange(of: demoMode) { _, on in
                    Task { if on { await obd.startDemo() } else { obd.stopDemo() } }
                }
        }
    }
}
