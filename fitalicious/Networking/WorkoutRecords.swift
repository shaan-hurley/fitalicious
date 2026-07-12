//
//  WorkoutRecords.swift
//  fitalicious
//
//  Codable wire types for the workout tables. WorkoutSet.loggedAt is
//  local-only (rest-time math); it doesn't exist remotely.
//

import Foundation

struct ExerciseRecord: Codable {
    let id: UUID
    let name: String
    let muscleGroup: String?
    let equipment: String?
    let isCustom: Bool
    let createdBy: UUID?

    enum CodingKeys: String, CodingKey {
        case id, name, equipment
        case muscleGroup = "muscle_group"
        case isCustom = "is_custom"
        case createdBy = "created_by"
    }

    init(_ model: Exercise) {
        id = model.id
        name = model.name
        muscleGroup = model.muscleGroup
        equipment = model.equipment
        isCustom = model.isCustom
        createdBy = model.createdBy
    }
}

struct ProgramRecord: Codable {
    let id: UUID
    let userID: UUID
    let name: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name
        case userID = "user_id"
        case createdAt = "created_at"
    }

    init(_ model: Program) {
        id = model.id
        userID = model.userID
        name = model.name
        createdAt = model.createdAt
    }
}

struct ProgramDayRecord: Codable {
    let id: UUID
    let programID: UUID
    let dayLabel: String
    let orderIndex: Int

    enum CodingKeys: String, CodingKey {
        case id
        case programID = "program_id"
        case dayLabel = "day_label"
        case orderIndex = "order_index"
    }

    init(_ model: ProgramDay) {
        id = model.id
        programID = model.programID
        dayLabel = model.dayLabel
        orderIndex = model.orderIndex
    }
}

struct ProgramDayExerciseRecord: Codable {
    let id: UUID
    let programDayID: UUID
    let exerciseID: UUID
    let targetSets: Int
    let targetReps: Int
    let orderIndex: Int

    enum CodingKeys: String, CodingKey {
        case id
        case programDayID = "program_day_id"
        case exerciseID = "exercise_id"
        case targetSets = "target_sets"
        case targetReps = "target_reps"
        case orderIndex = "order_index"
    }

    init(_ model: ProgramDayExercise) {
        id = model.id
        programDayID = model.programDayID
        exerciseID = model.exerciseID
        targetSets = model.targetSets
        targetReps = model.targetReps
        orderIndex = model.orderIndex
    }
}

struct WorkoutSessionRecord: Codable {
    let id: UUID
    let userID: UUID
    let programDayID: UUID?
    let startedAt: Date
    let endedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case programDayID = "program_day_id"
        case startedAt = "started_at"
        case endedAt = "ended_at"
    }

    init(_ model: WorkoutSession) {
        id = model.id
        userID = model.userID
        programDayID = model.programDayID
        startedAt = model.startedAt
        endedAt = model.endedAt
    }
}

struct WorkoutSetRecord: Codable {
    let id: UUID
    let sessionID: UUID
    let exerciseID: UUID
    let setNumber: Int
    let weight: Double?
    let reps: Int?
    let rpe: Double?
    let notes: String?
    let restSeconds: Int?

    enum CodingKeys: String, CodingKey {
        case id, weight, reps, rpe, notes
        case sessionID = "session_id"
        case exerciseID = "exercise_id"
        case setNumber = "set_number"
        case restSeconds = "rest_seconds"
    }

    init(_ model: WorkoutSet) {
        id = model.id
        sessionID = model.sessionID
        exerciseID = model.exerciseID
        setNumber = model.setNumber
        weight = model.weightKg
        reps = model.reps
        rpe = model.rpe
        notes = model.notes
        restSeconds = model.restSeconds
    }
}
