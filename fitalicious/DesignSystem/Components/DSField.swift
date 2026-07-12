//
//  DSField.swift
//  fitalicious
//
//  Standard text-input chrome: plate fill, hairline border.
//

import SwiftUI

struct DSFieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color.chalk)
            .padding(Spacing.l)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Color.plate)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Color.hairline)
            )
    }
}

extension View {
    func dsField() -> some View {
        modifier(DSFieldModifier())
    }
}

/// Numeric input with a persistent caption label above it — placeholders
/// disappear once a value is prefilled, labels don't.
struct DSLabeledField: View {
    let label: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .numberPad

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.ash)
            TextField("0", text: $text)
                .keyboardType(keyboard)
                .dsField()
        }
    }
}
