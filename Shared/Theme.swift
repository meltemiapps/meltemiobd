// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Liquid Glass + Aegean Blue design system shared by the iPhone, iPad and Apple Watch apps.

import SwiftUI

enum Aegean {
    static let abyss = Color(hex: 0x030A18)
    static let deep = Color(hex: 0x071A38)
    static let sapphire = Color(hex: 0x0B3D91)
    static let sky = Color(hex: 0x1E88E5)
    static let foam = Color(hex: 0x7FD3FF)
    static let sand = Color(hex: 0xF2E6C9)
    static let hairline = Color.white.opacity(0.18)

    static let good = Color(hex: 0x34D399)
    static let caution = Color(hex: 0xFBBF24)
    static let critical = Color(hex: 0xF87171)

    static let gradient = LinearGradient(
        colors: [abyss, deep, sapphire, sky],
        startPoint: .top, endPoint: .bottom
    )
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Health of a reading or the car, shown as a coloured badge.
enum Health: String, Codable, Sendable {
    case good, caution, critical, unknown

    var color: Color {
        switch self {
        case .good: Aegean.good
        case .caution: Aegean.caution
        case .critical: Aegean.critical
        case .unknown: .white.opacity(0.5)
        }
    }

    var label: String {
        switch self {
        case .good: "Good"
        case .caution: "Check"
        case .critical: "Act now"
        case .unknown: "No data"
        }
    }

    var symbol: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .critical: "xmark.octagon.fill"
        case .unknown: "questionmark.circle"
        }
    }
}

/// The deep-sea background: the Aegean gradient with two soft glows.
struct AegeanBackground: View {
    var body: some View {
        ZStack {
            Aegean.gradient
            RadialGradient(colors: [Aegean.foam.opacity(0.22), .clear], center: .topTrailing, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Aegean.sky.opacity(0.25), .clear], center: .bottomLeading, startRadius: 20, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// Frosted glass panel with a crisp hairline highlight.
struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: shape)
            .background(Aegean.deep.opacity(0.35), in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [Aegean.hairline, .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
            )
            .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22, padding: CGFloat = 16) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, padding: padding))
    }
}

/// Small rounded badge, for health, severity and status.
struct Badge: View {
    let text: String
    let color: Color
    var symbol: String?

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(color)
        .background(color.opacity(0.16), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.5))
    }
}

/// The MeltemiOBD logo: the App Store icon artwork, as a rounded glass tile.
struct LogoMark: View {
    var size: CGFloat = 44

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Aegean.hairline, lineWidth: 1))
            .shadow(color: Aegean.sky.opacity(0.45), radius: size * 0.12)
            .accessibilityHidden(true)
    }
}
