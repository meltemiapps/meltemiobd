// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case dashboard, faults, reminders, guide, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .faults: "Faults"
        case .reminders: "Reminders"
        case .guide: "Guide"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .faults: "exclamationmark.triangle"
        case .reminders: "bell.badge"
        case .guide: "book"
        case .settings: "gearshape"
        }
    }
}

/// Tabs on iPhone, a sidebar on iPad.
struct RootView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(OBDManager.self) private var obd
    @State private var selection: AppTab = .dashboard
    @State private var sidebarSelection: AppTab? = .dashboard

    var body: some View {
        if sizeClass == .regular {
            NavigationSplitView {
                List(AppTab.allCases, selection: $sidebarSelection) { tab in
                    Label(tab.title, systemImage: tab.symbol)
                        .badge(tab == .faults ? obd.activeCodes.count : 0)
                        .tag(tab)
                        .accessibilityIdentifier("tab.\(tab.rawValue)")
                }
                .navigationTitle("MeltemiOBD")
                .scrollContentBackground(.hidden)
                .background(AegeanBackground())
            } detail: {
                NavigationStack { screen(for: sidebarSelection ?? .dashboard) }
            }
        } else {
            TabView(selection: $selection) {
                ForEach(AppTab.allCases) { tab in
                    NavigationStack { screen(for: tab) }
                        .tabItem { Label(tab.title, systemImage: tab.symbol) }
                        .badge(tab == .faults ? obd.activeCodes.count : 0)
                        .tag(tab)
                }
            }
        }
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .dashboard: DashboardView()
        case .faults: FaultsView()
        case .reminders: RemindersView()
        case .guide: GuideView()
        case .settings: SettingsView()
        }
    }
}

/// Shared screen chrome: Aegean background and a glass navigation bar.
struct Screen<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding()
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
        }
        .background(AegeanBackground())
        .navigationTitle(title)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
    }
}
