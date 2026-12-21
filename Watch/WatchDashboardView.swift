// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

struct WatchDashboardView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        let s = store.snapshot
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Circle().fill(s.isConnected && store.isFresh ? Aegean.good : .gray).frame(width: 8, height: 8)
                        Text(s.isConnected ? s.source : "Open MeltemiOBD on iPhone")
                            .font(.footnote).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                    WatchRing(title: "RPM", value: s.rpm, range: 0...7000,
                              text: s.rpm.map { "\(Int($0))" } ?? "--", health: s.rpm == nil ? .unknown : .good)
                    HStack(spacing: 8) {
                        WatchTile(title: "Coolant", text: s.coolantText, health: s.coolantHealth, symbol: "thermometer.medium")
                        WatchTile(title: "Battery", text: s.batteryVolts.map { String(format: "%.1fV", $0) } ?? "--", health: s.batteryHealth, symbol: "bolt.car")
                    }
                    WatchTile(title: "Fault codes", text: "\(s.activeDTCs)", health: s.activeDTCs == 0 ? .good : .caution, symbol: "exclamationmark.triangle")
                    if s.updated != .distantPast {
                        Text("Updated \(s.updated.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("OBD")
            .containerBackground(Aegean.gradient, for: .navigation)
        }
    }
}

struct WatchRing: View {
    let title: String
    let value: Double?
    let range: ClosedRange<Double>
    let text: String
    let health: Health

    var body: some View {
        let fraction = value.map { min(max(($0 - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1) } ?? 0
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(.white.opacity(0.15), style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * fraction)
                .stroke(LinearGradient(colors: [Aegean.sky, Aegean.foam], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(135))
                .animation(.smooth, value: fraction)
            VStack(spacing: 0) {
                Text(text).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                Text(title).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(width: 104, height: 104)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(text)
    }
}

struct WatchTile: View {
    let title: String
    let text: String
    let health: Health
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: symbol).foregroundStyle(health.color)
                Text(title).font(.caption2).foregroundStyle(.secondary)
            }
            Text(text).font(.system(.headline, design: .rounded)).monospacedDigit()
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Aegean.hairline))
    }
}
