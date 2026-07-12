//
//  Typography.swift
//  fitalicious
//
//  Barlow Condensed (DIN-descended industrial) for numerals and display,
//  system SF for body/UI. All custom fonts are registered relative to a
//  Dynamic Type text style so accessibility sizes scale them.
//

import SwiftUI

enum DSFont {
    /// Big numerals: weights, ounces, kcal, streak counts.
    static func numeral(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("BarlowCondensed-Bold", size: size, relativeTo: style)
    }

    /// Display text: screen headlines, emphasized titles.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom("BarlowCondensed-SemiBold", size: size, relativeTo: style)
    }

    /// Condensed supporting text: units, compact labels.
    static func condensed(_ size: CGFloat, relativeTo style: Font.TextStyle = .headline) -> Font {
        .custom("BarlowCondensed-Medium", size: size, relativeTo: style)
    }
}

extension View {
    /// Section header treatment: condensed caps, tracked out — an engraved
    /// equipment label, used above cards and lists.
    func dsSectionHeader() -> some View {
        self
            .font(DSFont.display(15, relativeTo: .subheadline))
            .textCase(.uppercase)
            .kerning(1.6)
            .foregroundStyle(Color.ash)
    }

    func dsBody() -> some View {
        self.font(.body).foregroundStyle(Color.chalk)
    }

    func dsCaption() -> some View {
        self.font(.footnote).foregroundStyle(Color.ash)
    }
}
