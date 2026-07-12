//
//  EmptyDomainCard.swift
//  fitalicious
//
//  Dashboard empty state for a domain with no data (or no feature) yet.
//

import SwiftUI

struct EmptyDomainCard: View {
    let icon: String
    let title: String
    let message: String
    var accent: Color = .ash

    var body: some View {
        DSCard {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(spacing: Spacing.s) {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(accent)
                    Text(title)
                        .dsSectionHeader()
                }
                Text(message)
                    .dsCaption()
            }
        }
    }
}
