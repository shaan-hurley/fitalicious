//
//  SessionDetailView.swift
//  fitalicious
//
//  Read-only view of a finished session: sets grouped by exercise.
//

import SwiftUI

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var setsByExercise: [(exercise: Exercise, sets: [WorkoutSet])] {
        let grouped = Dictionary(grouping: store.sets(in: session), by: \.exerciseID)
        return grouped.compactMap { exerciseID, sets in
            guard let exercise = store.exercisesByID[exerciseID] else { return nil }
            return (exercise, sets.sorted { $0.setNumber < $1.setNumber })
        }
        .sorted { ($0.sets.first?.loggedAt ?? .distantPast) < ($1.sets.first?.loggedAt ?? .distantPast) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(session.startedAt.formatted(date: .complete, time: .shortened))
                        .dsSectionHeader()
                    Text(title)
                        .font(DSFont.display(32, relativeTo: .largeTitle))
                        .foregroundStyle(Color.chalk)
                }

                let summary = store.summary(for: session)
                HStack(spacing: Spacing.xl) {
                    StatBlock(label: "Sets", value: "\(summary.sets)", size: .medium)
                    StatBlock(label: "Exercises", value: "\(summary.exercises)", size: .medium)
                    StatBlock(label: "Volume", value: "\(Int(WorkoutStore.lb(fromKg: summary.volumeKg)).formatted())",
                              unit: "lb", tint: .ember, size: .medium)
                }

                ForEach(setsByExercise, id: \.exercise.id) { group in
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text(group.exercise.name)
                            .dsSectionHeader()
                        DSCard(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(group.sets.enumerated()), id: \.element.id) { index, set in
                                    HStack(spacing: Spacing.m) {
                                        Text("Set \(set.setNumber)")
                                            .font(.caption)
                                            .foregroundStyle(Color.ash)
                                            .frame(width: 48, alignment: .leading)
                                        Text("\(WorkoutStore.formatLb(set.weightKg)) lb × \(set.reps.map(String.init) ?? "—")")
                                            .font(DSFont.condensed(16, relativeTo: .subheadline))
                                            .foregroundStyle(Color.chalk)
                                        if let rpe = set.rpe {
                                            Text("@\(rpe.formatted())")
                                                .font(.caption)
                                                .foregroundStyle(Color.brass)
                                        }
                                        Spacer()
                                        if let rest = set.restSeconds {
                                            Text("\(rest)s rest")
                                                .font(.caption)
                                                .foregroundStyle(Color.ash.opacity(0.7))
                                        }
                                    }
                                    .padding(.horizontal, Spacing.l)
                                    .padding(.vertical, Spacing.m)

                                    if index < group.sets.count - 1 {
                                        Divider()
                                            .overlay(Color.hairline)
                                            .padding(.leading, Spacing.l)
                                    }
                                }
                            }
                        }
                    }
                }

                Button("Delete session", role: .destructive) {
                    store.deleteSession(session)
                    dismiss()
                }
                .buttonStyle(.dsGhost)
            }
            .padding(Spacing.l)
        }
        .background(Color.coal)
    }

    private var title: String {
        if let dayID = session.programDayID, let day = store.day(withID: dayID) {
            return day.dayLabel
        }
        return "Freeform"
    }
}
