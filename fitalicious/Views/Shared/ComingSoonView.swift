//
//  ComingSoonView.swift
//  fitalicious
//
//  Structured placeholder for domains that aren't built yet. Honest about
//  what's coming, styled like the rest of the app — not a broken screen.
//

import SwiftUI

struct ComingSoonView: View {
    struct Feature {
        let icon: String
        let text: String
    }

    let title: String
    let icon: String
    let accent: Color
    let message: String
    let features: [Feature]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                ScreenHeader(title: title)

                DSCard(padding: Spacing.xl) {
                    VStack(alignment: .leading, spacing: Spacing.l) {
                        Image(systemName: icon)
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(accent)
                            .frame(width: 56, height: 56)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(accent.opacity(0.12))
                            )
                        Text("In the rack, not loaded yet.")
                            .font(DSFont.display(24, relativeTo: .title2))
                            .foregroundStyle(Color.chalk)
                        Text(message)
                            .dsCaption()
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text("What's coming")
                        .dsSectionHeader()
                    DSCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(features.enumerated()), id: \.offset) { index, feature in
                                HStack(spacing: Spacing.m) {
                                    Image(systemName: feature.icon)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.ash)
                                        .frame(width: 24)
                                    Text(feature.text)
                                        .dsBody()
                                    Spacer()
                                }
                                .padding(Spacing.l)
                                if index < features.count - 1 {
                                    Divider()
                                        .overlay(Color.hairline)
                                        .padding(.leading, Spacing.l)
                                }
                            }
                        }
                    }
                }
            }
            .padding(Spacing.l)
        }
        .background(Color.coal)
    }
}

/// Standard screen header: date kicker + condensed display title.
struct ScreenHeader: View {
    let title: String
    var showDate: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if showDate {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .dsSectionHeader()
            }
            Text(title)
                .font(DSFont.display(36, relativeTo: .largeTitle))
                .foregroundStyle(Color.chalk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
