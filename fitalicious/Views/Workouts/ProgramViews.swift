//
//  ProgramViews.swift
//  fitalicious
//
//  Program detail (days) and day detail (exercises with targets).
//

import SwiftUI

struct ProgramDetailView: View {
    let program: Program
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var addingDay = false
    @State private var newDayLabel = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                ScreenHeader(title: program.name)

                let days = store.days(for: program)
                VStack(alignment: .leading, spacing: Spacing.m) {
                    HStack {
                        Text("Training days")
                            .dsSectionHeader()
                        Spacer()
                        Button {
                            addingDay = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ember)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Color.ember.opacity(0.12)))
                        }
                        .accessibilityLabel("Add day")
                    }

                    if days.isEmpty {
                        DSCard {
                            Text("Add training days — e.g. Push A, Pull A, Legs A.")
                                .dsCaption()
                        }
                    } else {
                        DSCard(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                                    HStack(spacing: Spacing.m) {
                                        NavigationLink(value: day) {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(day.dayLabel)
                                                        .dsBody()
                                                    Text("\(store.dayExercises(for: day).count) exercises")
                                                        .font(.caption)
                                                        .foregroundStyle(Color.ash)
                                                }
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(Color.ash.opacity(0.6))
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            store.deleteDay(day)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(Color.ash.opacity(0.7))
                                                .frame(width: 28, height: 28)
                                        }
                                        .accessibilityLabel("Delete \(day.dayLabel)")
                                    }
                                    .padding(Spacing.l)

                                    if index < days.count - 1 {
                                        Divider()
                                            .overlay(Color.hairline)
                                            .padding(.leading, Spacing.l)
                                    }
                                }
                            }
                        }
                    }
                }

                Button("Delete program", role: .destructive) {
                    store.deleteProgram(program)
                    dismiss()
                }
                .buttonStyle(.dsGhost)
            }
            .padding(Spacing.l)
        }
        .background(Color.coal)
        .navigationDestination(for: ProgramDay.self) { day in
            DayDetailView(day: day)
        }
        .alert("New training day", isPresented: $addingDay) {
            TextField("Label (e.g. Push A)", text: $newDayLabel)
            Button("Add") {
                let label = newDayLabel.trimmingCharacters(in: .whitespaces)
                if !label.isEmpty { store.addDay(to: program, label: label) }
                newDayLabel = ""
            }
            Button("Cancel", role: .cancel) { newDayLabel = "" }
        }
    }
}

struct DayDetailView: View {
    let day: ProgramDay
    @Environment(WorkoutStore.self) private var store

    @State private var pickingExercise = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                ScreenHeader(title: day.dayLabel)

                let entries = store.dayExercises(for: day)
                VStack(alignment: .leading, spacing: Spacing.m) {
                    HStack {
                        Text("Exercises")
                            .dsSectionHeader()
                        Spacer()
                        Button {
                            pickingExercise = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ember)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Color.ember.opacity(0.12)))
                        }
                        .accessibilityLabel("Add exercise")
                    }

                    if entries.isEmpty {
                        DSCard {
                            Text("No exercises yet. Add them in the order you'll run them.")
                                .dsCaption()
                        }
                    } else {
                        DSCard(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                    HStack(spacing: Spacing.m) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(store.exercisesByID[entry.exerciseID]?.name ?? "Unknown exercise")
                                                .dsBody()
                                            if let muscle = store.exercisesByID[entry.exerciseID]?.muscleGroup {
                                                Text(muscle.capitalized)
                                                    .font(.caption)
                                                    .foregroundStyle(Color.ash)
                                            }
                                        }
                                        Spacer()
                                        Text("\(entry.targetSets) × \(entry.targetReps)")
                                            .font(DSFont.condensed(17, relativeTo: .body))
                                            .foregroundStyle(Color.ember)
                                        Button {
                                            store.removeDayExercise(entry)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(Color.ash.opacity(0.7))
                                                .frame(width: 28, height: 28)
                                        }
                                        .accessibilityLabel("Remove exercise")
                                    }
                                    .padding(Spacing.l)

                                    if index < entries.count - 1 {
                                        Divider()
                                            .overlay(Color.hairline)
                                            .padding(.leading, Spacing.l)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(Spacing.l)
        }
        .background(Color.coal)
        .sheet(isPresented: $pickingExercise) {
            ExercisePickerSheet(withTargets: true) { exercise, sets, reps in
                store.addExercise(to: day, exercise: exercise, sets: sets, reps: reps)
            }
        }
    }
}
