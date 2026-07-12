//
//  LoadedBar.swift
//  fitalicious
//
//  The signature progress element: plates loaded onto a barbell sleeve.
//  A thin track is the sleeve, progress renders as plate slabs sliding on,
//  and the collar at the end locks brass when the goal is hit.
//

import SwiftUI

struct LoadedBar: View {
    /// 0...∞ where 1.0 = goal. Values past 1 keep the collar locked brass.
    var progress: Double
    var tint: Color = .steel
    /// Plate height; the component's total height is this + collar overhang.
    var plateHeight: CGFloat = 26

    private let slabWidth: CGFloat = 9
    private let slabGap: CGFloat = 3
    private let collarWidth: CGFloat = 4

    private var goalReached: Bool { progress >= 1 }

    var body: some View {
        GeometryReader { geo in
            let trackWidth = geo.size.width - collarWidth
            let filled = trackWidth * min(max(progress, 0), 1)

            ZStack(alignment: .leading) {
                // Sleeve
                Capsule()
                    .fill(Color.chalk.opacity(0.10))
                    .frame(height: 4)

                // Knurl ticks at each eighth
                ForEach(1..<8) { i in
                    Rectangle()
                        .fill(Color.chalk.opacity(0.12))
                        .frame(width: 1, height: 10)
                        .offset(x: trackWidth * CGFloat(i) / 8)
                }

                // Plates
                plates(filledWidth: filled)

                // Collar
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(goalReached ? Color.brass : Color.chalk.opacity(0.35))
                    .frame(width: collarWidth, height: plateHeight + 8)
                    .offset(x: trackWidth)
                    .animation(.easeOut(duration: 0.25), value: goalReached)
            }
            .frame(height: geo.size.height, alignment: .center)
        }
        .frame(height: plateHeight + 10)
        .animation(.spring(duration: 0.45), value: progress)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }

    @ViewBuilder
    private func plates(filledWidth: CGFloat) -> some View {
        let unit = slabWidth + slabGap
        let fullSlabs = max(0, Int(filledWidth / unit))
        let remainder = filledWidth - CGFloat(fullSlabs) * unit

        HStack(spacing: slabGap) {
            ForEach(0..<fullSlabs, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(tint)
                    .frame(width: slabWidth, height: plateHeight)
            }
            if remainder > 2 {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(tint.opacity(0.85))
                    .frame(width: min(remainder, slabWidth), height: plateHeight)
            }
        }
    }
}

#Preview {
    VStack(spacing: Spacing.xl) {
        LoadedBar(progress: 0.0)
        LoadedBar(progress: 0.4)
        LoadedBar(progress: 0.85)
        LoadedBar(progress: 1.0)
        LoadedBar(progress: 1.3, tint: .steel)
        LoadedBar(progress: 0.6, tint: .brass, plateHeight: 14)
    }
    .padding()
    .background(Color.coal)
    .preferredColorScheme(.dark)
}
