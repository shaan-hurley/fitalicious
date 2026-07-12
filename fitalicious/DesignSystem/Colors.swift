//
//  Colors.swift
//  fitalicious
//
//  Iron & Chalk palette. The color sets live in Assets.xcassets (light/dark
//  variants resolve automatically) and Xcode generates the accessors:
//
//    .coal   background — warm near-black rubber flooring (light: chalk paper)
//    .plate  surface/cards — one step lifted from coal (light: white)
//    .chalk  text primary — chalky off-white (light: ink)
//    .ash    text secondary — warm gray
//    .ember  primary accent — oxide red-orange, primary actions only
//    .steel  secondary accent — 20kg-plate blue, owns the Water domain
//    .brass  semantic success — PRs, streaks, goal hit; doubles as warning
//
//  Authored dark-first: dark values are the design, light is the adaptation.
//  This file only adds tokens derived from those assets.
//

import SwiftUI

extension Color {
    /// Hairline card borders. Chalk at low opacity adapts to both modes.
    static let hairline = Color.chalk.opacity(0.08)
}
