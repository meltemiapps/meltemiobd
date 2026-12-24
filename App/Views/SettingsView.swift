// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

struct SettingsView: View {
    @Environment(OBDManager.self) private var obd
    @Environment(ReminderStore.self) private var reminders
    @AppStorage(AppDefaults.useMetric) private var metric = true
    @AppStorage(AppDefaults.demoMode) private var demoMode = AppDefaults.isSimulator
    @AppStorage(AppDefaults.proMode) private var proMode = false
    @State private var reportURL: URL?
    @State private var exportError: String?

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "1.0.0") (\(info?["CFBundleVersion"] as? String ?? "1"))"
    }

    var body: some View {
        Form {
            Section("Display") {
                Picker("Units", selection: $metric) {
                    Text("Metric (km/h, °C)").tag(true)
                    Text("Imperial (mph, °F)").tag(false)
                }
                .accessibilityIdentifier("unitsPicker")
                Toggle("Pro mode", isOn: $proMode)
            }
            Section {
                Toggle("Demo Mode", isOn: $demoMode)
                    .accessibilityIdentifier("demoToggle")
                if obd.state.isConnected, !obd.isDemo {
                    Button("Disconnect \(obd.sourceName)", role: .destructive) { obd.disconnect() }
                }
            } header: {
                Text("Connection")
            } footer: {
                Text("Demo Mode simulates a car with live data and sample fault codes, so you can learn the app before your adapter arrives.")
            }
            Section {
                Button("Prepare diagnostic report (JSON)", systemImage: "doc.badge.gearshape") { prepareReport() }
                    .accessibilityIdentifier("prepareReportButton")
                if let reportURL {
                    ShareLink(item: reportURL) {
                        Label("Share \(reportURL.lastPathComponent)", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("shareReportLink")
                }
                if let exportError { Text(exportError).foregroundStyle(Aegean.critical) }
            } header: {
                Text("Export")
            } footer: {
                Text("Live readings, fault codes and reminders, made on this device. It goes only where you share it.")
            }
            Section("Privacy") {
                Label("No tracking, analytics or ads", systemImage: "eye.slash")
                Label("No network connections or accounts", systemImage: "wifi.slash")
                Label("Data stays on this device", systemImage: "iphone")
                Label("Privacy manifest: no data collected", systemImage: "checkmark.shield")
            }
            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("Licence", value: "GPLv3")
                NavigationLink("GNU General Public License v3") { LicenseView() }
                    .accessibilityIdentifier("licenseLink")
                Link(destination: URL(string: "https://github.com/meltemiapps/meltemiobd")!) {
                    Label("Source code (GitHub)", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Link(destination: URL(string: "https://meltemiapps.co.uk/meltemiobd/privacy/")!) {
                    Label("Privacy policy", systemImage: "hand.raised")
                }
                Link(destination: URL(string: "https://meltemiapps.co.uk/meltemiobd/support/")!) {
                    Label("Support", systemImage: "questionmark.circle")
                }
                Link(destination: URL(string: "https://www.meltemiapps.co.uk")!) {
                    Label("Meltemi Apps Ltd · meltemiapps.co.uk", systemImage: "safari")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AegeanBackground())
        .navigationTitle("Settings")
    }

    private func prepareReport() {
        let report = DiagnosticReport.make(
            source: obd.sourceName, protocolName: obd.protocolName, adapterVersion: obd.adapterVersion,
            metric: metric, live: obd.live, active: obd.activeCodes, pending: obd.pendingCodes, permanent: obd.permanentCodes, scan: obd.codeScan, reminders: reminders.sorted
        )
        do {
            reportURL = try report.writeTemporaryFile()
            exportError = nil
        } catch {
            exportError = error.localizedDescription
        }
    }
}

struct LicenseView: View {
    private var text: String {
        guard let url = Bundle.main.url(forResource: "LICENSE", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "See https://www.gnu.org/licenses/gpl-3.0.html" }
        return text
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("MeltemiOBD is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It is distributed WITHOUT ANY WARRANTY.")
                    .font(.subheadline)
                    .glassCard()
                Text(text).font(.caption.monospaced()).textSelection(.enabled)
            }
            .padding()
        }
        .background(AegeanBackground())
        .navigationTitle("Licence")
    }
}
