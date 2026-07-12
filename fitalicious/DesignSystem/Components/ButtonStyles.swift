//
//  ButtonStyles.swift
//  fitalicious
//

import SwiftUI

/// Filled ember action button. One per screen, ideally.
struct DSPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            // Fixed warm white, not .chalk: chalk flips to ink in light mode,
            // which would put dark text on the ember fill.
            .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Color.ember)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Hairline-outlined secondary button.
struct DSGhostButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(Color.chalk)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(configuration.isPressed ? Color.chalk.opacity(0.06) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Color.chalk.opacity(0.25))
            )
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == DSPrimaryButtonStyle {
    static var dsPrimary: DSPrimaryButtonStyle { .init() }
}

extension ButtonStyle where Self == DSGhostButtonStyle {
    static var dsGhost: DSGhostButtonStyle { .init() }
}

#Preview {
    VStack(spacing: Spacing.l) {
        Button("Log Water") {}.buttonStyle(.dsPrimary)
        Button("Edit Containers") {}.buttonStyle(.dsGhost)
        Button("Disabled") {}.buttonStyle(.dsPrimary).disabled(true)
    }
    .padding()
    .background(Color.coal)
    .preferredColorScheme(.dark)
}
