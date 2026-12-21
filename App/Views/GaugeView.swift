// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

/// Animated 270° ring gauge in Aegean blue.
struct GaugeView: View {
    let title: String
    let value: Double?
    let range: ClosedRange<Double>
    let text: String
    let unit: String
    var health: Health = .unknown
    var identifier: String

    private var fraction: Double {
        guard let value else { return 0 }
        return min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(.white.opacity(0.1), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(135))
                Circle()
                    .trim(from: 0, to: 0.75 * fraction)
                    .stroke(
                        AngularGradient(colors: [Aegean.sky, Aegean.foam, health == .critical ? Aegean.critical : Aegean.foam], center: .center, startAngle: .degrees(0), endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(135))
                    .shadow(color: Aegean.foam.opacity(0.5), radius: 6)
                    .animation(.smooth(duration: 0.5), value: fraction)
                VStack(spacing: 0) {
                    Text(text)
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.smooth, value: text)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 18)
            }
            .frame(width: 130, height: 130)
            HStack(spacing: 6) {
                Circle().fill(health.color).frame(width: 7, height: 7)
                Text(title).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .glassCard(padding: 14)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(text) \(unit)")
        .accessibilityIdentifier(identifier)
    }
}

/// Connection status capsule for the header.
struct ConnectionPill: View {
    let state: ConnectionState
    let isDemo: Bool

    private var color: Color {
        switch state {
        case .connected: isDemo ? Aegean.foam : Aegean.good
        case .failed: Aegean.critical
        case .idle: .white.opacity(0.5)
        default: Aegean.caution
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
                .shadow(color: color, radius: 4)
            Text(state.label).font(.caption.weight(.semibold)).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Aegean.hairline))
        .accessibilityIdentifier("connectionPill")
    }
}
