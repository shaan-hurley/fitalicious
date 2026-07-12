//
//  WaterModels.swift
//  fitalicious
//
//  SwiftData mirrors of the water tables. Local rows are the UI's source of
//  truth; syncState tracks what still needs to reach Supabase.
//

import Foundation
import SwiftData

enum SyncState: Int {
    case synced = 0
    case pendingUpsert = 1
    case pendingDelete = 2
}

@Model
final class WaterLog {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var amountML: Int
    var containerPreset: String?
    var loggedAt: Date
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        amountML: Int,
        containerPreset: String? = nil,
        loggedAt: Date = .now,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.amountML = amountML
        self.containerPreset = containerPreset
        self.loggedAt = loggedAt
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class WaterContainer {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var name: String
    var amountML: Int
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        name: String,
        amountML: Int,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.name = name
        self.amountML = amountML
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class WaterTarget {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var dailyGoalML: Int
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        dailyGoalML: Int,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.dailyGoalML = dailyGoalML
        self.syncStateRaw = syncState.rawValue
    }
}
