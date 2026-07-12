//
//  StatBlock.swift
//  fitalicious
//
//  The big-numeral moment: label, condensed bold value, optional unit.
//

import SwiftUI

struct StatBlock: View {
    enum Size {
        case hero, large, medium

        var valueFont: Font {
            switch self {
            case .hero: DSFont.numeral(64, relativeTo: .largeTitle)
            case .large: DSFont.numeral(44, relativeTo: .title)
            case .medium: DSFont.numeral(30, relativeTo: .title2)
            }
        }

        var unitFont: Font {
            switch self {
            case .hero: DSFont.condensed(24, relativeTo: .title3)
            case .large: DSFont.condensed(19, relativeTo: .headline)
            case .medium: DSFont.condensed(15, relativeTo: .subheadline)
            }
        }
    }

    let label: String
    let value: String
    var unit: String?
    var tint: Color = .chalk
    var size: Size = .large

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .dsSectionHeader()
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(value)
                    .font(size.valueFont)
                    .foregroundStyle(tint)
                if let unit {
                    Text(unit)
                        .font(size.unitFont)
                        .foregroundStyle(Color.ash)
                }
            }
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.xl) {
        StatBlock(label: "Water", value: "34", unit: "of 85 oz", tint: .steel, size: .hero)
        StatBlock(label: "Calories left", value: "1,240", unit: "kcal", size: .large)
        StatBlock(label: "Streak", value: "12", unit: "days", tint: .brass, size: .medium)
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.coal)
    .preferredColorScheme(.dark)
}
