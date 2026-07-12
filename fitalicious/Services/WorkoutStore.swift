//
//  WorkoutStore.swift
//  fitalicious
//
//  Offline-first store for the workout domain. Push order respects FKs:
//  exercises → programs → days → day exercises → sessions → sets.
//  The "active session" is simply the latest session with ended_at == nil,
//  so a force-quit mid-workout resumes cleanly from local data.
//

import Foundation
import Observation
import SwiftData
import Supabase

@Observable
@MainActor
final class WorkoutStore {
    static let kgPerLb = 0.45359237
    /// How far back sessions/sets are reconciled (also the PR lookback).
    private static let pullWindowDays = 90

    private let modelContext: ModelContext
    let userID: UUID

    private(set) var exercises: [Exercise] = []
    private(set) var programs: [Program] = []
    private(set) var activeSession: WorkoutSession?
    private(set) var recentSessions: [WorkoutSession] = []
    private(set) var isSyncing = false

    init(modelContext: ModelContext, userID: UUID) {
        self.modelContext = modelContext
        self.userID = userID
        refreshFromLocal()
    }

    // MARK: - Units

    static func lb(fromKg kg: Double) -> Double { kg / kgPerLb }
    static func kg(fromLb lb: Double) -> Double { lb * kgPerLb }

    static func formatLb(_ kg: Double?) -> String {
        guard let kg else { return "—" }
        let lb = lb(fromKg: kg)
        let rounded = (lb * 2).rounded() / 2   // nearest 0.5 lb
        return rounded == rounded.rounded()
            ? String(Int(rounded))
            : String(format: "%.1f", rounded)
    }

    // MARK: - Catalog

    var exercisesByID: [UUID: Exercise] {
        Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
    }

    func searchExercises(_ query: String) -> [Exercise] {
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return exercises }
        return exercises.filter { $0.name.lowercased().contains(trimmed) }
    }

    func createCustomExercise(name: String, muscleGroup: String?, equipment: String?) -> Exercise {
        let exercise = Exercise(
            name: name, muscleGroup: muscleGroup, equipment: equipment,
            isCustom: true, createdBy: userID)
        modelContext.insert(exercise)
        saveAndRefresh()
        Task { await sync() }
        return exercise
    }

    // MARK: - Programs

    func days(for program: Program) -> [ProgramDay] {
        let programID = program.id
        let deleted = SyncState.pendingDelete.rawValue
        let descriptor = FetchDescriptor<ProgramDay>(
            predicate: #Predicate { $0.programID == programID && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.orderIndex)])
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func dayExercises(for day: ProgramDay) -> [ProgramDayExercise] {
        let dayID = day.id
        let deleted = SyncState.pendingDelete.rawValue
        let descriptor = FetchDescriptor<ProgramDayExercise>(
            predicate: #Predicate { $0.programDayID == dayID && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.orderIndex)])
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func day(withID id: UUID) -> ProgramDay? {
        let descriptor = FetchDescriptor<ProgramDay>(predicate: #Predicate { $0.id == id })
        return ((try? modelContext.fetch(descriptor)) ?? []).first
    }

    @discardableResult
    func createProgram(name: String) -> Program {
        let program = Program(userID: userID, name: name)
        modelContext.insert(program)
        saveAndRefresh()
        Task { await sync() }
        return program
    }

    func deleteProgram(_ program: Program) {
        for day in days(for: program) { markDayDeleted(day) }
        program.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    @discardableResult
    func addDay(to program: Program, label: String) -> ProgramDay {
        let day = ProgramDay(
            programID: program.id, dayLabel: label,
            orderIndex: (days(for: program).map(\.orderIndex).max() ?? -1) + 1)
        modelContext.insert(day)
        saveAndRefresh()
        Task { await sync() }
        return day
    }

    func deleteDay(_ day: ProgramDay) {
        markDayDeleted(day)
        saveAndRefresh()
        Task { await sync() }
    }

    private func markDayDeleted(_ day: ProgramDay) {
        for entry in dayExercises(for: day) { entry.syncState = .pendingDelete }
        day.syncState = .pendingDelete
    }

    func addExercise(to day: ProgramDay, exercise: Exercise, sets: Int, reps: Int) {
        let entry = ProgramDayExercise(
            programDayID: day.id, exerciseID: exercise.id,
            targetSets: sets, targetReps: reps,
            orderIndex: (dayExercises(for: day).map(\.orderIndex).max() ?? -1) + 1)
        modelContext.insert(entry)
        saveAndRefresh()
        Task { await sync() }
    }

    func removeDayExercise(_ entry: ProgramDayExercise) {
        entry.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    // MARK: - Sessions

    @discardableResult
    func startSession(programDay: ProgramDay?) -> WorkoutSession {
        let session = WorkoutSession(userID: userID, programDayID: programDay?.id)
        modelContext.insert(session)
        saveAndRefresh()
        Task { await sync() }
        return session
    }

    func endSession(_ session: WorkoutSession) {
        session.endedAt = .now
        session.syncState = .pendingUpsert
        saveAndRefresh()
        Task { await sync() }
    }

    func deleteSession(_ session: WorkoutSession) {
        for set in sets(in: session) { set.syncState = .pendingDelete }
        session.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    func sets(in session: WorkoutSession) -> [WorkoutSet] {
        let sessionID = session.id
        let deleted = SyncState.pendingDelete.rawValue
        let descriptor = FetchDescriptor<WorkoutSet>(
            predicate: #Predicate { $0.sessionID == sessionID && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.loggedAt)])
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func sets(in session: WorkoutSession, exerciseID: UUID) -> [WorkoutSet] {
        sets(in: session).filter { $0.exerciseID == exerciseID }
    }

    @discardableResult
    func logSet(session: WorkoutSession, exerciseID: UUID,
                weightKg: Double?, reps: Int?, rpe: Double?) -> (set: WorkoutSet, isPR: Bool) {
        let existing = sets(in: session, exerciseID: exerciseID)
        let rest: Int? = sets(in: session).last.map {
            min(600, Int(Date.now.timeIntervalSince($0.loggedAt)))
        }
        let isPR: Bool = {
            guard let weightKg else { return false }
            let previousMax = maxWeightKg(exerciseID: exerciseID)
            return previousMax != nil && weightKg > previousMax!
        }()

        let set = WorkoutSet(
            sessionID: session.id, exerciseID: exerciseID,
            setNumber: existing.count + 1, weightKg: weightKg,
            reps: reps, rpe: rpe, restSeconds: rest)
        modelContext.insert(set)
        saveAndRefresh()
        Task { await sync() }
        return (set, isPR)
    }

    func deleteSet(_ set: WorkoutSet) {
        set.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    // MARK: - History & PRs

    func summary(for session: WorkoutSession) -> (sets: Int, volumeKg: Double, exercises: Int) {
        let sessionSets = sets(in: session)
        let volume = sessionSets.reduce(0.0) { $0 + (($1.weightKg ?? 0) * Double($1.reps ?? 0)) }
        return (sessionSets.count, volume, Set(sessionSets.map(\.exerciseID)).count)
    }

    /// Max weight for an exercise across the local window (PR baseline).
    func maxWeightKg(exerciseID: UUID) -> Double? {
        let deleted = SyncState.pendingDelete.rawValue
        let descriptor = FetchDescriptor<WorkoutSet>(
            predicate: #Predicate { $0.exerciseID == exerciseID && $0.syncStateRaw != deleted })
        let all = (try? modelContext.fetch(descriptor)) ?? []
        return all.compactMap(\.weightKg).max()
    }

    /// Suggestion for prefilling the input row: last set of this exercise.
    func lastSet(exerciseID: UUID) -> WorkoutSet? {
        let deleted = SyncState.pendingDelete.rawValue
        var descriptor = FetchDescriptor<WorkoutSet>(
            predicate: #Predicate { $0.exerciseID == exerciseID && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return ((try? modelContext.fetch(descriptor)) ?? []).first
    }

    // MARK: - Sync

    private var client: SupabaseClient { SupabaseService.client }

    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        await pushPending()
        await pullRemote()
        refreshFromLocal()
    }

    private func pushPending() async {
        let uid = userID
        let up = SyncState.pendingUpsert.rawValue
        let del = SyncState.pendingDelete.rawValue

        do {
            let upExercises = try modelContext.fetch(FetchDescriptor<Exercise>(
                predicate: #Predicate { $0.syncStateRaw == up }))
            if !upExercises.isEmpty {
                try await client.from("exercises").upsert(upExercises.map(ExerciseRecord.init)).execute()
                upExercises.forEach { $0.syncState = .synced }
            }

            let upPrograms = try modelContext.fetch(FetchDescriptor<Program>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upPrograms.isEmpty {
                try await client.from("programs").upsert(upPrograms.map(ProgramRecord.init)).execute()
                upPrograms.forEach { $0.syncState = .synced }
            }

            let upDays = try modelContext.fetch(FetchDescriptor<ProgramDay>(
                predicate: #Predicate { $0.syncStateRaw == up }))
            if !upDays.isEmpty {
                try await client.from("program_days").upsert(upDays.map(ProgramDayRecord.init)).execute()
                upDays.forEach { $0.syncState = .synced }
            }

            let upDayExercises = try modelContext.fetch(FetchDescriptor<ProgramDayExercise>(
                predicate: #Predicate { $0.syncStateRaw == up }))
            if !upDayExercises.isEmpty {
                try await client.from("program_day_exercises")
                    .upsert(upDayExercises.map(ProgramDayExerciseRecord.init)).execute()
                upDayExercises.forEach { $0.syncState = .synced }
            }

            let upSessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upSessions.isEmpty {
                try await client.from("workout_sessions")
                    .upsert(upSessions.map(WorkoutSessionRecord.init)).execute()
                upSessions.forEach { $0.syncState = .synced }
            }

            let upSets = try modelContext.fetch(FetchDescriptor<WorkoutSet>(
                predicate: #Predicate { $0.syncStateRaw == up }))
            if !upSets.isEmpty {
                try await client.from("workout_sets").upsert(upSets.map(WorkoutSetRecord.init)).execute()
                upSets.forEach { $0.syncState = .synced }
            }

            // Deletes: children before parents.
            let delSets = try modelContext.fetch(FetchDescriptor<WorkoutSet>(
                predicate: #Predicate { $0.syncStateRaw == del }))
            if !delSets.isEmpty {
                try await client.from("workout_sets").delete()
                    .in("id", values: delSets.map(\.id.uuidString)).execute()
                delSets.forEach { modelContext.delete($0) }
            }

            let delSessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == del }))
            if !delSessions.isEmpty {
                try await client.from("workout_sessions").delete()
                    .in("id", values: delSessions.map(\.id.uuidString)).execute()
                delSessions.forEach { modelContext.delete($0) }
            }

            let delDayExercises = try modelContext.fetch(FetchDescriptor<ProgramDayExercise>(
                predicate: #Predicate { $0.syncStateRaw == del }))
            if !delDayExercises.isEmpty {
                try await client.from("program_day_exercises").delete()
                    .in("id", values: delDayExercises.map(\.id.uuidString)).execute()
                delDayExercises.forEach { modelContext.delete($0) }
            }

            let delDays = try modelContext.fetch(FetchDescriptor<ProgramDay>(
                predicate: #Predicate { $0.syncStateRaw == del }))
            if !delDays.isEmpty {
                try await client.from("program_days").delete()
                    .in("id", values: delDays.map(\.id.uuidString)).execute()
                delDays.forEach { modelContext.delete($0) }
            }

            let delPrograms = try modelContext.fetch(FetchDescriptor<Program>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == del }))
            if !delPrograms.isEmpty {
                try await client.from("programs").delete()
                    .in("id", values: delPrograms.map(\.id.uuidString)).execute()
                delPrograms.forEach { modelContext.delete($0) }
            }

            try modelContext.save()
        } catch {
            // Offline or server error: rows stay pending, next sync retries.
        }
    }

    private func pullRemote() async {
        let uid = userID
        let synced = SyncState.synced.rawValue
        let calendar = Calendar.current
        let windowStart = calendar.date(
            byAdding: .day, value: -Self.pullWindowDays,
            to: calendar.startOfDay(for: .now)) ?? .now

        do {
            // Exercise catalog: global seeds + own customs (small table).
            let remoteExercises: [ExerciseRecord] = try await client.from("exercises")
                .select().execute().value
            let localExercises = try modelContext.fetch(FetchDescriptor<Exercise>(predicate: nil))
            let localExercisesByID = Dictionary(uniqueKeysWithValues: localExercises.map { ($0.id, $0) })
            for record in remoteExercises where localExercisesByID[record.id] == nil {
                modelContext.insert(Exercise(
                    id: record.id, name: record.name, muscleGroup: record.muscleGroup,
                    equipment: record.equipment, isCustom: record.isCustom,
                    createdBy: record.createdBy, syncState: .synced))
            }

            // Programs / days / day exercises: full set, RLS-scoped.
            let remotePrograms: [ProgramRecord] = try await client.from("programs")
                .select().eq("user_id", value: uid).execute().value
            let localPrograms = try modelContext.fetch(FetchDescriptor<Program>(
                predicate: #Predicate { $0.userID == uid }))
            let localProgramsByID = Dictionary(uniqueKeysWithValues: localPrograms.map { ($0.id, $0) })
            let remoteProgramIDs = Set(remotePrograms.map(\.id))
            for record in remotePrograms {
                if let local = localProgramsByID[record.id] {
                    if local.syncState == .synced { local.name = record.name }
                } else {
                    modelContext.insert(Program(
                        id: record.id, userID: record.userID, name: record.name,
                        createdAt: record.createdAt, syncState: .synced))
                }
            }
            for local in localPrograms where local.syncStateRaw == synced && !remoteProgramIDs.contains(local.id) {
                modelContext.delete(local)
            }

            let remoteDays: [ProgramDayRecord] = try await client.from("program_days")
                .select().execute().value
            let localDays = try modelContext.fetch(FetchDescriptor<ProgramDay>(predicate: nil))
            let localDaysByID = Dictionary(uniqueKeysWithValues: localDays.map { ($0.id, $0) })
            let remoteDayIDs = Set(remoteDays.map(\.id))
            for record in remoteDays {
                if let local = localDaysByID[record.id] {
                    if local.syncState == .synced {
                        local.dayLabel = record.dayLabel
                        local.orderIndex = record.orderIndex
                    }
                } else {
                    modelContext.insert(ProgramDay(
                        id: record.id, programID: record.programID,
                        dayLabel: record.dayLabel, orderIndex: record.orderIndex,
                        syncState: .synced))
                }
            }
            for local in localDays where local.syncStateRaw == synced && !remoteDayIDs.contains(local.id) {
                modelContext.delete(local)
            }

            let remoteDayExercises: [ProgramDayExerciseRecord] = try await client
                .from("program_day_exercises").select().execute().value
            let localDayExercises = try modelContext.fetch(
                FetchDescriptor<ProgramDayExercise>(predicate: nil))
            let localDayExercisesByID = Dictionary(uniqueKeysWithValues: localDayExercises.map { ($0.id, $0) })
            let remoteDayExerciseIDs = Set(remoteDayExercises.map(\.id))
            for record in remoteDayExercises {
                if let local = localDayExercisesByID[record.id] {
                    if local.syncState == .synced {
                        local.targetSets = record.targetSets
                        local.targetReps = record.targetReps
                        local.orderIndex = record.orderIndex
                    }
                } else {
                    modelContext.insert(ProgramDayExercise(
                        id: record.id, programDayID: record.programDayID,
                        exerciseID: record.exerciseID, targetSets: record.targetSets,
                        targetReps: record.targetReps, orderIndex: record.orderIndex,
                        syncState: .synced))
                }
            }
            for local in localDayExercises where local.syncStateRaw == synced && !remoteDayExerciseIDs.contains(local.id) {
                modelContext.delete(local)
            }

            // Sessions in window + their sets.
            let remoteSessions: [WorkoutSessionRecord] = try await client.from("workout_sessions")
                .select().eq("user_id", value: uid)
                .gte("started_at", value: ISO8601DateFormatter().string(from: windowStart))
                .execute().value
            let localSessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>(
                predicate: #Predicate { $0.userID == uid && $0.startedAt >= windowStart }))
            let localSessionsByID = Dictionary(uniqueKeysWithValues: localSessions.map { ($0.id, $0) })
            let remoteSessionIDs = Set(remoteSessions.map(\.id))
            for record in remoteSessions {
                if let local = localSessionsByID[record.id] {
                    if local.syncState == .synced {
                        local.programDayID = record.programDayID
                        local.startedAt = record.startedAt
                        local.endedAt = record.endedAt
                    }
                } else {
                    modelContext.insert(WorkoutSession(
                        id: record.id, userID: record.userID,
                        programDayID: record.programDayID, startedAt: record.startedAt,
                        endedAt: record.endedAt, syncState: .synced))
                }
            }
            for local in localSessions where local.syncStateRaw == synced && !remoteSessionIDs.contains(local.id) {
                modelContext.delete(local)
            }

            if !remoteSessionIDs.isEmpty {
                let remoteSets: [WorkoutSetRecord] = try await client.from("workout_sets")
                    .select().in("session_id", values: remoteSessionIDs.map(\.uuidString))
                    .execute().value
                let sessionIDs = remoteSessionIDs
                let localSets = try modelContext.fetch(FetchDescriptor<WorkoutSet>(
                    predicate: #Predicate { sessionIDs.contains($0.sessionID) }))
                let localSetsByID = Dictionary(uniqueKeysWithValues: localSets.map { ($0.id, $0) })
                let remoteSetIDs = Set(remoteSets.map(\.id))
                for record in remoteSets {
                    if let local = localSetsByID[record.id] {
                        if local.syncState == .synced {
                            local.weightKg = record.weight
                            local.reps = record.reps
                            local.rpe = record.rpe
                            local.notes = record.notes
                            local.restSeconds = record.restSeconds
                        }
                    } else {
                        modelContext.insert(WorkoutSet(
                            id: record.id, sessionID: record.sessionID,
                            exerciseID: record.exerciseID, setNumber: record.setNumber,
                            weightKg: record.weight, reps: record.reps, rpe: record.rpe,
                            notes: record.notes, restSeconds: record.restSeconds,
                            syncState: .synced))
                    }
                }
                for local in localSets where local.syncStateRaw == synced && !remoteSetIDs.contains(local.id) {
                    modelContext.delete(local)
                }
            }

            try modelContext.save()
        } catch {
            // Offline: local cache carries the UI.
        }
    }

    // MARK: - Local refresh

    private func saveAndRefresh() {
        try? modelContext.save()
        refreshFromLocal()
    }

    private func refreshFromLocal() {
        let uid = userID
        let deleted = SyncState.pendingDelete.rawValue

        let exerciseDescriptor = FetchDescriptor<Exercise>(
            predicate: #Predicate { $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.name)])
        exercises = (try? modelContext.fetch(exerciseDescriptor)) ?? []

        let programDescriptor = FetchDescriptor<Program>(
            predicate: #Predicate { $0.userID == uid && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.createdAt)])
        programs = (try? modelContext.fetch(programDescriptor)) ?? []

        let sessionDescriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.userID == uid && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        let allSessions = (try? modelContext.fetch(sessionDescriptor)) ?? []
        activeSession = allSessions.first { $0.endedAt == nil }
        recentSessions = Array(allSessions.filter { $0.endedAt != nil }.prefix(20))
    }
}
