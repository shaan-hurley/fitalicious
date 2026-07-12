//
//  BodyView.swift
//  fitalicious
//
//  Placeholder — Body bundles body tracking and the wellness domains
//  (sleep, mood, steps, supplements) behind one tab.
//

import SwiftUI

struct BodyView: View {
    var body: some View {
        NavigationStack {
            ComingSoonView(
                title: "Body",
                icon: "figure.arms.open",
                accent: .steel,
                message: "Everything about the machine you're maintaining — body tracking first, then sleep, mood, steps, and supplements.",
                features: [
                    .init(icon: "scalemass.fill", text: "Weight log with trend line"),
                    .init(icon: "ruler.fill", text: "Body measurements"),
                    .init(icon: "camera.fill", text: "Progress photos"),
                    .init(icon: "moon.zzz.fill", text: "Sleep — synced from Apple Health"),
                    .init(icon: "face.smiling.fill", text: "Mood and energy check-ins"),
                    .init(icon: "shoeprints.fill", text: "Steps — synced from Apple Health"),
                    .init(icon: "pills.fill", text: "Supplement tracking"),
                ]
            )
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }
}

#Preview {
    BodyView()
        .preferredColorScheme(.dark)
}
