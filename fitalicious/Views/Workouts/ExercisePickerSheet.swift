//
//  ExercisePickerSheet.swift
//  fitalicious
//
//  Searchable exercise catalog with optional target sets × reps, plus
//  custom exercise creation. Used by the program builder (withTargets) and
//  live sessions (without).
//

import SwiftUI

struct ExercisePickerSheet: View {
    let withTargets: Bool
    let onAdd: (Exercise, Int, Int) -> Void

    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selected: Exercise?
    @State private var targetSets = 3
    @State private var targetReps = 8
    @State private var creatingCustom = false

    var body: some View {
        SheetScaffold(title: "Add exercise") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                TextField("Search exercises", text: $query)
                    .autocorrectionDisabled()
                    .dsField()

                if let selected {
                    selectedPanel(selected)
                }

                let results = store.searchExercises(query)
                if results.isEmpty {
                    Text("Nothing matches. Create it as a custom exercise.")
                        .dsCaption()
                } else {
                    DSCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(results.prefix(30).enumerated()), id: \.element.id) { index, exercise in
                                Button {
                                    selected = exercise
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(exercise.name)
                                                .dsBody()
                                            Text([exercise.muscleGroup?.capitalized, exercise.equipment?.capitalized]
                                                .compactMap { $0 }.joined(separator: " · "))
                                                .font(.caption)
                                                .foregroundStyle(Color.ash)
                                        }
                                        Spacer()
                                        if selected?.id == exercise.id {
                                            Image(systemName: "checkmark")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(Color.ember)
                                        }
                                    }
                                    .padding(Spacing.l)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if index < min(results.count, 30) - 1 {
                                    Divider()
                                        .overlay(Color.hairline)
                                        .padding(.leading, Spacing.l)
                                }
                            }
                        }
                    }
                }

                Button("Create custom exercise") { creatingCustom = true }
                    .buttonStyle(.dsGhost)
            }
        }
        .sheet(isPresented: $creatingCustom) {
            CustomExerciseSheet { exercise in
                selected = exercise
            }
        }
    }

    @ViewBuilder
    private func selectedPanel(_ exercise: Exercise) -> some View {
        DSCard {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text(exercise.name)
                    .font(DSFont.display(20, relativeTo: .headline))
                    .foregroundStyle(Color.chalk)

                if withTargets {
                    HStack(spacing: Spacing.xl) {
                        targetStepper("Sets", value: $targetSets, range: 1...10)
                        targetStepper("Reps", value: $targetReps, range: 1...30)
                    }
                }

                Button(withTargets ? "Add \(targetSets) × \(targetReps)" : "Add to session") {
                    onAdd(exercise, targetSets, targetReps)
                    dismiss()
                }
                .buttonStyle(.dsPrimary)
            }
        }
    }

    private func targetStepper(_ label: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.ash)
            HStack(spacing: Spacing.m) {
                Button {
                    value.wrappedValue = max(range.lowerBound, value.wrappedValue - 1)
                } label: {
                    Image(systemName: "minus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.chalk)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.chalk.opacity(0.06)))
                }
                .buttonStyle(.plain)
                Text("\(value.wrappedValue)")
                    .font(DSFont.numeral(24, relativeTo: .title3))
                    .foregroundStyle(Color.chalk)
                    .frame(minWidth: 32)
                Button {
                    value.wrappedValue = min(range.upperBound, value.wrappedValue + 1)
                } label: {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.chalk)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.chalk.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct CustomExerciseSheet: View {
    let onCreated: (Exercise) -> Void

    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var muscleGroup = "chest"
    @State private var equipment = "barbell"

    private let muscleGroups = ["chest", "back", "legs", "shoulders", "arms", "core", "other"]
    private let equipmentOptions = ["barbell", "dumbbell", "machine", "cable", "bodyweight", "other"]

    var body: some View {
        SheetScaffold(title: "Custom exercise") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                TextField("Name", text: $name)
                    .dsField()

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Muscle group")
                        .font(.caption)
                        .foregroundStyle(Color.ash)
                    Picker("Muscle group", selection: $muscleGroup) {
                        ForEach(muscleGroups, id: \.self) { Text($0.capitalized) }
                    }
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Equipment")
                        .font(.caption)
                        .foregroundStyle(Color.ash)
                    Picker("Equipment", selection: $equipment) {
                        ForEach(equipmentOptions, id: \.self) { Text($0.capitalized) }
                    }
                    .pickerStyle(.segmented)
                }

                Button("Create") {
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    let exercise = store.createCustomExercise(
                        name: trimmed, muscleGroup: muscleGroup, equipment: equipment)
                    dismiss()
                    onCreated(exercise)
                }
                .buttonStyle(.dsPrimary)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}
