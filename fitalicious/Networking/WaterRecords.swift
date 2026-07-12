//
//  WaterRecords.swift
//  fitalicious
//
//  Codable wire types for the water tables (explicit snake_case keys — the
//  supabase-swift decoder does not convert case).
//

import Foundation

struct WaterLogRecord: Codable {
    let id: UUID
    let userID: UUID
    let amountML: Int
    let containerPreset: String?
    let loggedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case amountML = "amount_ml"
        case containerPreset = "container_preset"
        case loggedAt = "logged_at"
    }

    init(_ model: WaterLog) {
        id = model.id
        userID = model.userID
        amountML = model.amountML
        containerPreset = model.containerPreset
        loggedAt = model.loggedAt
    }
}

struct WaterContainerRecord: Codable {
    let id: UUID
    let userID: UUID
    let name: String
    let amountML: Int

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case name
        case amountML = "amount_ml"
    }

    init(_ model: WaterContainer) {
        id = model.id
        userID = model.userID
        name = model.name
        amountML = model.amountML
    }
}

struct WaterTargetRecord: Codable {
    let id: UUID
    let userID: UUID
    let dailyGoalML: Int

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case dailyGoalML = "daily_goal_ml"
    }

    init(_ model: WaterTarget) {
        id = model.id
        userID = model.userID
        dailyGoalML = model.dailyGoalML
    }
}
