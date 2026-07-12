//
//  WorkoutsView.swift
//  fitalicious
//
//  Workouts home: start/resume a session, manage programs, recent history.
//

import SwiftUI

struct WorkoutsView: View {
    @Environment(WorkoutStore.self) private var store

    @State private var showDayPicker = false
    @State private var goToActiveSession = false
    @State private var creatingProgram = false
    @State private var newProgramName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    ScreenHeader(title: "Workouts")
                    startCard
                    programsSection
                    historySection
                }
                .padding(Spacing.l)
            }
            .background(Color.coal)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .refreshable { await store.sync() }
            .navigationDestination(isPresented: $goToActiveSession) {
                if let session = store.activeSession {
                    ActiveSessionView(session: session)
                }
            }
            .navigationDestination(for: Program.self) { program in
                ProgramDetailView(program: program)
            }
            .navigationDestination(for: WorkoutSession.self) { session in
                SessionDetailView(session: session)
            }
            .sheet(isPresented: $showDayPicker) {
                DayPickerSheet { day in
                    showDayPicker = false
                    store.startSession(programDay: day)
                    goToActiveSession = true
                }
            }
            .alert("New program", isPresented: $creatingProgram) {
                TextField("Name (e.g. PPL, Upper/Lower)", text: $newProgramName)
                Button("Create") {
                    let name = newProgramName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { store.createProgram(name: name) }
                    newProgramName = ""
                }
                Button("Cancel", role: .cancel) { newProgramName = "" }
            }
        }
    }

    // MARK: - Start / resume

    private var startCard: some View {
        DSCard(padding: Spacing.xl) {
            if let active = store.activeSession {
                let summary = store.summary(for: active)
                VStack(alignment: .leading, spacing: Spacing.l) {
                    HStack(spacing: Spacing.s) {
                        Circle()
                            .fill(Color.ember)
                            .frame(width: 8, height: 8)
                        Text("Session in progress")
                            .dsSectionHeader()
                    }
                    Text(sessionLabel(active))
                        .font(DSFont.display(26, relativeTo: .title2))
                        .foregroundStyle(Color.chalk)
                    Text("Started \(active.startedAt.formatted(date: .omitted, time: .shortened)) · \(summary.sets) sets logged")
                        .dsCaption()
                    Button("Resume session") { goToActiveSession = true }
                        .buttonStyle(.dsPrimary)
                }
            } else {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    Text("Start training")
                        .dsSectionHeader()
                    Button("Start from program") { showDayPicker = true }
                        .buttonStyle(.dsPrimary)
                        .disabled(store.programs.isEmpty)
                    Button("Freeform session") {
                        store.startSession(programDay: nil)
                        goToActiveSession = true
                    }
                    .buttonStyle(.dsGhost)
                    if store.programs.isEmpty {
                        Text("Build a program below to unlock program days.")
                            .dsCaption()
                    }
                }
            }
        }
    }

    func sessionLabel(_ session: WorkoutSession) -> String {
        if let dayID = session.programDayID, let day = store.day(withID: dayID) {
            return day.dayLabel
        }
        return "Freeform"
    }

    // MARK: - Programs

    private var programsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Text("Programs")
                    .dsSectionHeader()
                Spacer()
                Button {
                    creatingProgram = true
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ember)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.ember.opacity(0.12)))
                }
                .accessibilityLabel("New program")
            }

            if store.programs.isEmpty {
                DSCard {
                    Text("No programs yet. Create one and add training days — Push A, Pull A, Legs…")
                        .dsCaption()
                }
            } else {
                DSCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(store.programs.enumerated()), id: \.element.id) { index, program in
                            NavigationLink(value: program) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(program.name)
                                            .dsBody()
                                        Text("\(store.days(for: program).count) days")
                                            .font(.caption)
                                            .foregroundStyle(Color.ash)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.ash.opacity(0.6))
                                }
                                .padding(Spacing.l)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if index < store.programs.count - 1 {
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

    // MARK: - History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("History")
                .dsSectionHeader()

            if store.recentSessions.isEmpty {
                DSCard {
                    Text("No finished sessions yet. The log starts with the first one.")
                        .dsCaption()
                }
            } else {
                DSCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(store.recentSessions.enumerated()), id: \.element.id) { index, session in
                            let summary = store.summary(for: session)
                            NavigationLink(value: session) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(sessionLabel(session))
                                            .dsBody()
                                        Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
                                            .font(.caption)
                                            .foregroundStyle(Color.ash)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(summary.sets) sets")
                                            .font(DSFont.condensed(16, relativeTo: .subheadline))
                                            .foregroundStyle(Color.ember)
                                        Text("\(Int(WorkoutStore.lb(fromKg: summary.volumeKg)).formatted()) lb total")
                                            .font(.caption)
                                            .foregroundStyle(Color.ash)
                                    }
                                }
                                .padding(Spacing.l)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if index < store.recentSessions.count - 1 {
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
}

// MARK: - Program day picker (for starting a session)

struct DayPickerSheet: View {
    let onPick: (ProgramDay) -> Void
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        SheetScaffold(title: "Pick a day") {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                ForEach(store.programs, id: \.id) { program in
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text(program.name)
                            .dsSectionHeader()
                        let days = store.days(for: program)
                        if days.isEmpty {
                            Text("No days in this program yet.")
                                .dsCaption()
                        } else {
                            DSCard(padding: 0) {
                                VStack(spacing: 0) {
                                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                                        Button {
                                            onPick(day)
                                        } label: {
                                            HStack {
                                                Text(day.dayLabel)
                                                    .dsBody()
                                                Spacer()
                                                Text("\(store.dayExercises(for: day).count) exercises")
                                                    .font(.caption)
                                                    .foregroundStyle(Color.ash)
                                            }
                                            .padding(Spacing.l)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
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
                }
            }
        }
    }
}
