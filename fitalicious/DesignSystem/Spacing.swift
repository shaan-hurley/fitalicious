//
//  Spacing.swift
//  fitalicious
//
//  The only spacing and radius values views may use. No ad-hoc padding.
//

import CoreGraphics

enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 48
}

enum Radius {
    /// Chips, small tags.
    static let chip: CGFloat = 8
    /// Buttons, inputs, controls.
    static let control: CGFloat = 12
    /// Cards, sheets.
    static let card: CGFloat = 16
}
