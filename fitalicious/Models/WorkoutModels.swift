//
//  WorkoutModels.swift
//  fitalicious
//
//  SwiftData mirrors of the workout tables. Exercise is a shared catalog
//  (seeded globally + user customs); everything else is per-user.
//

import Foundation
import SwiftData

@Model
final class Exercise {
    @Attribute(.unique) var id: UUID
    var name: String
    var muscleGroup: String?
    var equipment: String?
    var isCustom: Bool
    var createdBy: UUID?
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        muscleGroup: String? = nil,
        equipment: String? = nil,
        isCustom: Bool = false,
        createdBy: UUID? = nil,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.name = name
        self.muscleGroup = muscleGroup
        self.equipment = equipment
        self.isCustom = isCustom
        self.createdBy = createdBy
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class Program {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var name: String
    var createdAt: Date
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        name: String,
        createdAt: Date = .now,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.name = name
        self.createdAt = createdAt
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class ProgramDay {
    @Attribute(.unique) var id: UUID
    var programID: UUID
    var dayLabel: String
    var orderIndex: Int
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        programID: UUID,
        dayLabel: String,
        orderIndex: Int,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.programID = programID
        self.dayLabel = dayLabel
        self.orderIndex = orderIndex
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class ProgramDayExercise {
    @Attribute(.unique) var id: UUID
    var programDayID: UUID
    var exerciseID: UUID
    var targetSets: Int
    var targetReps: Int
    var orderIndex: Int
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        programDayID: UUID,
        exerciseID: UUID,
        targetSets: Int,
        targetReps: Int,
        orderIndex: Int,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.programDayID = programDayID
        self.exerciseID = exerciseID
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.orderIndex = orderIndex
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class WorkoutSession {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var programDayID: UUID?
    var startedAt: Date
    var endedAt: Date?
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        programDayID: UUID? = nil,
        startedAt: Date = .now,
        endedAt: Date? = nil,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.programDayID = programDayID
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class WorkoutSet {
    @Attribute(.unique) var id: UUID
    var sessionID: UUID
    var exerciseID: UUID
    var setNumber: Int
    /// Stored in kg (schema-consistent with body_logs.weight_kg); UI is lb.
    var weightKg: Double?
    var reps: Int?
    var rpe: Double?
    var notes: String?
    var restSeconds: Int?
    var loggedAt: Date
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        sessionID: UUID,
        exerciseID: UUID,
        setNumber: Int,
        weightKg: Double? = nil,
        reps: Int? = nil,
        rpe: Double? = nil,
        notes: String? = nil,
        restSeconds: Int? = nil,
        loggedAt: Date = .now,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.sessionID = sessionID
        self.exerciseID = exerciseID
        self.setNumber = setNumber
        self.weightKg = weightKg
        self.reps = reps
        self.rpe = rpe
        self.notes = notes
        self.restSeconds = restSeconds
        self.loggedAt = loggedAt
        self.syncStateRaw = syncState.rawValue
    }
}
