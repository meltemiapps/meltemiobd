// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

struct GuideView: View {
    var body: some View {
        Screen(title: "Guide") {
            Text("Honest, independent advice. No sponsored picks and no affiliate links.")
                .font(.subheadline).foregroundStyle(.secondary)
            ForEach(GuideContent.sections) { section in
                NavigationLink(value: section) {
                    HStack(spacing: 14) {
                        Image(systemName: section.symbol)
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .background(Aegean.sky.opacity(0.25), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(section.title).font(.headline)
                            Text(section.summary).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .glassCard(padding: 12)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("guide.\(section.id)")
            }
        }
        .navigationDestination(for: GuideSection.self) { GuideDetailView(section: $0) }
    }
}

struct GuideDetailView: View {
    let section: GuideSection

    var body: some View {
        Screen(title: section.title) {
            ForEach(section.groups, id: \.0) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.0).font(.headline)
                    ForEach(group.1) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                if item.warning { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Aegean.caution) }
                                Text(item.title).font(.subheadline.weight(.semibold))
                                if let tag = item.tag { Badge(text: tag, color: Aegean.foam) }
                            }
                            Text(item.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .glassCard()
            }
        }
    }
}
