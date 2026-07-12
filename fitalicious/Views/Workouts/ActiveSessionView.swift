//
//  ActiveSessionView.swift
//  fitalicious
//
//  Live set logging: per-exercise cards with weight/reps/RPE entry, PR
//  detection, and the rest timer — a Loaded Bar unloading as rest runs out.
//

import SwiftUI

struct ActiveSessionView: View {
    let session: WorkoutSession
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var extraExerciseIDs: [UUID] = []
    @State private var pickingExercise = false
    @State private var restEnd: Date?
    @State private var restTotal: Double = 90
    @AppStorage("restDurationSeconds") private var restDuration = 90
    @State private var setHaptic = 0
    @State private var prHaptic = 0
    @State private var showPRBanner = false

    /// Program-day exercises first (in order), then anything added ad hoc or
    /// already logged (e.g. after relaunch mid-session).
    private var exerciseIDs: [UUID] {
        var ordered: [UUID] = []
        if let dayID = session.programDayID, let day = store.day(withID: dayID) {
            ordered += store.dayExercises(for: day).map(\.exerciseID)
        }
        for id in extraExerciseIDs where !ordered.contains(id) {
            ordered.append(id)
        }
        for set in store.sets(in: session) where !ordered.contains(set.exerciseID) {
            ordered.append(set.exerciseID)
        }
        return ordered
    }

    private var targetsByExercise: [UUID: ProgramDayExercise] {
        guard let dayID = session.programDayID, let day = store.day(withID: dayID) else { return [:] }
        return Dictionary(uniqueKeysWithValues: store.dayExercises(for: day).map { ($0.exerciseID, $0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                header

                if showPRBanner {
                    prBanner
                }

                ForEach(exerciseIDs, id: \.self) { exerciseID in
                    if let exercise = store.exercisesByID[exerciseID] {
                        ExerciseLogCard(
                            session: session,
                            exercise: exercise,
                            target: targetsByExercise[exerciseID]
                        ) { isPR in
                            setHaptic += 1
                            if isPR {
                                prHaptic += 1
                                withAnimation(.snappy) { showPRBanner = true }
                                Task {
                                    try? await Task.sleep(for: .seconds(3))
                                    withAnimation(.easeOut) { showPRBanner = false }
                                }
                            }
                            startRest()
                        }
                    }
                }

                Button("Add exercise") { pickingExercise = true }
                    .buttonStyle(.dsGhost)

                Button("Finish session") {
                    store.endSession(session)
                    dismiss()
                }
                .buttonStyle(.dsPrimary)
            }
            .padding(Spacing.l)
        }
        .background(Color.coal)
        .safeAreaInset(edge: .bottom) {
            if restEnd != nil {
                restBar
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: setHaptic)
        .sensoryFeedback(.success, trigger: prHaptic)
        .sheet(isPresented: $pickingExercise) {
            ExercisePickerSheet(withTargets: false) { exercise, _, _ in
                extraExerciseIDs.append(exercise.id)
            }
        }
        .task(id: restEnd) {
            guard let restEnd else { return }
            let remaining = restEnd.timeIntervalSinceNow
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
            }
            if !Task.isCancelled {
                self.restEnd = nil
                setHaptic += 1
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.s) {
                Circle().fill(Color.ember).frame(width: 8, height: 8)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(elapsedString(to: context.date))
                        .font(DSFont.condensed(16, relativeTo: .subheadline))
                        .foregroundStyle(Color.ash)
                        .monospacedDigit()
                }
            }
            Text(sessionTitle)
                .font(DSFont.display(32, relativeTo: .largeTitle))
                .foregroundStyle(Color.chalk)
        }
    }

    private var sessionTitle: String {
        if let dayID = session.programDayID, let day = store.day(withID: dayID) {
            return day.dayLabel
        }
        return "Freeform"
    }

    private func elapsedString(to date: Date) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(session.startedAt)))
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    private var prBanner: some View {
        DSCard {
            HStack(spacing: Spacing.m) {
                Image(systemName: "trophy.fill")
                    .foregroundStyle(Color.brass)
                Text("New PR on the bar.")
                    .font(DSFont.display(18, relativeTo: .headline))
                    .foregroundStyle(Color.brass)
            }
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: - Rest timer

    private func startRest() {
        restTotal = Double(restDuration)
        restEnd = Date.now.addingTimeInterval(restTotal)
    }

    private var restBar: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let remaining = max(0, restEnd?.timeIntervalSince(context.date) ?? 0)
            HStack(spacing: Spacing.m) {
                Text(String(format: "%d:%02d", Int(remaining) / 60, Int(remaining) % 60))
                    .font(DSFont.numeral(28, relativeTo: .title2))
                    .foregroundStyle(Color.chalk)
                    .monospacedDigit()
                    .frame(width: 76, alignment: .leading)

                LoadedBar(progress: restTotal > 0 ? remaining / restTotal : 0,
                          tint: .ember, plateHeight: 12)

                ForEach([60, 90, 120], id: \.self) { seconds in
                    Button("\(seconds / 60):\(String(format: "%02d", seconds % 60))") {
                        restDuration = seconds
                        startRest()
                    }
                    .font(.caption.weight(restDuration == seconds ? .bold : .regular))
                    .foregroundStyle(restDuration == seconds ? Color.ember : Color.ash)
                }

                Button {
                    restEnd = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ash)
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Skip rest")
            }
            .padding(Spacing.l)
            .background(.thinMaterial)
        }
    }
}

// MARK: - Per-exercise logging card

struct ExerciseLogCard: View {
    let session: WorkoutSession
    let exercise: Exercise
    let target: ProgramDayExercise?
    let onSetLogged: (Bool) -> Void

    @Environment(WorkoutStore.self) private var store

    @State private var weightText = ""
    @State private var repsText = ""
    @State private var rpe: Double?
    @State private var prefilled = false

    private var loggedSets: [WorkoutSet] {
        store.sets(in: session, exerciseID: exercise.id)
    }

    var body: some View {
        DSCard {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(alignment: .firstTextBaseline) {
                    Text(exercise.name)
                        .font(DSFont.display(20, relativeTo: .headline))
                        .foregroundStyle(Color.chalk)
                    Spacer()
                    if let target {
                        Text("\(target.targetSets) × \(target.targetReps)")
                            .font(DSFont.condensed(16, relativeTo: .subheadline))
                            .foregroundStyle(Color.ember)
                    }
                }

                if let best = store.maxWeightKg(exerciseID: exercise.id) {
                    Text("Best: \(WorkoutStore.formatLb(best)) lb")
                        .font(.caption)
                        .foregroundStyle(Color.ash)
                }

                if !loggedSets.isEmpty {
                    VStack(spacing: Spacing.s) {
                        ForEach(loggedSets, id: \.id) { set in
                            HStack(spacing: Spacing.m) {
                                Text("Set \(set.setNumber)")
                                    .font(.caption)
                                    .foregroundStyle(Color.ash)
                                    .frame(width: 44, alignment: .leading)
                                Text("\(WorkoutStore.formatLb(set.weightKg)) lb × \(set.reps.map(String.init) ?? "—")")
                                    .font(DSFont.condensed(16, relativeTo: .subheadline))
                                    .foregroundStyle(Color.chalk)
                                if let rpe = set.rpe {
                                    Text("@\(rpe.formatted())")
                                        .font(.caption)
                                        .foregroundStyle(Color.brass)
                                }
                                Spacer()
                                Button {
                                    store.deleteSet(set)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Color.ash.opacity(0.6))
                                        .frame(width: 24, height: 24)
                                }
                                .accessibilityLabel("Delete set \(set.setNumber)")
                            }
                        }
                    }
                }

                HStack(alignment: .bottom, spacing: Spacing.s) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("lb")
                            .font(.caption2)
                            .foregroundStyle(Color.ash)
                        TextField("0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .dsField()
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("reps")
                            .font(.caption2)
                            .foregroundStyle(Color.ash)
                        TextField("0", text: $repsText)
                            .keyboardType(.numberPad)
                            .dsField()
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("RPE")
                            .font(.caption2)
                            .foregroundStyle(Color.ash)
                        Menu {
                            Button("—") { rpe = nil }
                            ForEach([6.0, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { value in
                                Button(value.formatted()) { rpe = value }
                            }
                        } label: {
                            Text(rpe?.formatted() ?? "—")
                                .foregroundStyle(Color.chalk)
                                .frame(width: 52)
                                .padding(.vertical, Spacing.l)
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

                    Button {
                        logSet()
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.bold))
                            .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                            .frame(width: 52, height: 52)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(Color.ember)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(Double(weightText) == nil && Int(repsText) == nil)
                    .accessibilityLabel("Log set")
                }
            }
        }
        .onAppear {
            guard !prefilled else { return }
            prefilled = true
            if let last = store.lastSet(exerciseID: exercise.id) {
                if let kg = last.weightKg { weightText = WorkoutStore.formatLb(kg) }
                if let reps = last.reps { repsText = String(reps) }
            } else if let target {
                repsText = String(target.targetReps)
            }
        }
    }

    private func logSet() {
        let weightKg = Double(weightText).map(WorkoutStore.kg(fromLb:))
        let reps = Int(repsText)
        let result = store.logSet(
            session: session, exerciseID: exercise.id,
            weightKg: weightKg, reps: reps, rpe: rpe)
        onSetLogged(result.isPR)
    }
}
