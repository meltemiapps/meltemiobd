// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

@main
struct MeltemiOBDWatchApp: App {
    @State private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            WatchDashboardView()
                .environment(store)
                .task { store.activate() }
        }
    }
}
