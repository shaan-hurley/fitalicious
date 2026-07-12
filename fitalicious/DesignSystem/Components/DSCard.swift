//
//  DSCard.swift
//  fitalicious
//
//  Standard surface container. No shadows in dark mode — elevation comes
//  from the lifted fill plus hairline border.
//

import SwiftUI

struct DSCard<Content: View>: View {
    var padding: CGFloat = Spacing.l
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(Color.plate)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Color.hairline)
            )
    }
}

#Preview {
    VStack(spacing: Spacing.l) {
        DSCard {
            Text("Card content")
                .dsBody()
        }
    }
    .padding()
    .background(Color.coal)
    .preferredColorScheme(.dark)
}
