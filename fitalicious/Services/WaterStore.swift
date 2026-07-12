//
//  WaterStore.swift
//  fitalicious
//
//  The offline-first pattern all domains will follow:
//
//    UI  ←reads─  SwiftData (source of truth for display)
//    UI  ─writes→ SwiftData (marked pendingUpsert/pendingDelete) → sync()
//    sync(): push pending changes to Supabase, then pull + reconcile.
//
//  Sync failures leave rows pending; the next sync retries. Remote rows only
//  overwrite local rows that are fully synced, so offline edits always win
//  until they've been pushed.
//

import Foundation
import Observation
import SwiftData
import Supabase

@Observable
@MainActor
final class WaterStore {
    static let defaultGoalML = 2500
    static let mlPerOz = 29.5735
    /// How far back pullRemote reconciles logs.
    private static let pullWindowDays = 30

    private let modelContext: ModelContext
    let userID: UUID

    private(set) var todayLogs: [WaterLog] = []
    private(set) var containers: [WaterContainer] = []
    private(set) var goalML: Int = WaterStore.defaultGoalML
    private(set) var isSyncing = false

    init(modelContext: ModelContext, userID: UUID) {
        self.modelContext = modelContext
        self.userID = userID
        refreshFromLocal()
    }

    // MARK: - Derived values

    var todayTotalML: Int { todayLogs.reduce(0) { $0 + $1.amountML } }
    var progress: Double { goalML > 0 ? Double(todayTotalML) / Double(goalML) : 0 }
    var todayOz: Int { Self.oz(fromML: todayTotalML) }
    var goalOz: Int { Self.oz(fromML: goalML) }
    var remainingOz: Int { max(0, goalOz - todayOz) }
    var surplusOz: Int { max(0, todayOz - goalOz) }

    static func oz(fromML ml: Int) -> Int { Int((Double(ml) / mlPerOz).rounded()) }
    static func ml(fromOz oz: Int) -> Int { Int((Double(oz) * mlPerOz).rounded()) }

    // MARK: - Mutations (local-first, then sync)

    func log(amountML: Int, presetName: String?) {
        modelContext.insert(WaterLog(userID: userID, amountML: amountML, containerPreset: presetName))
        saveAndRefresh()
        Task { await sync() }
    }

    func deleteLog(_ log: WaterLog) {
        log.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    func addContainer(name: String, amountML: Int) {
        modelContext.insert(WaterContainer(userID: userID, name: name, amountML: amountML))
        saveAndRefresh()
        Task { await sync() }
    }

    func updateContainer(_ container: WaterContainer, name: String, amountML: Int) {
        container.name = name
        container.amountML = amountML
        container.syncState = .pendingUpsert
        saveAndRefresh()
        Task { await sync() }
    }

    func deleteContainer(_ container: WaterContainer) {
        container.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    func setGoal(ml: Int) {
        if let target = fetchTarget() {
            target.dailyGoalML = ml
            target.syncState = .pendingUpsert
        } else {
            modelContext.insert(WaterTarget(userID: userID, dailyGoalML: ml))
        }
        saveAndRefresh()
        Task { await sync() }
    }

    // MARK: - Sync

    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        await pushPending()
        await pullRemote()
        refreshFromLocal()
    }

    private var client: SupabaseClient { SupabaseService.client }

    private func pushPending() async {
        let uid = userID
        let up = SyncState.pendingUpsert.rawValue
        let del = SyncState.pendingDelete.rawValue

        do {
            // Logs
            let upLogs = try modelContext.fetch(FetchDescriptor<WaterLog>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upLogs.isEmpty {
                try await client.from("water_logs").upsert(upLogs.map(WaterLogRecord.init)).execute()
                upLogs.forEach { $0.syncState = .synced }
            }
            let delLogs = try modelContext.fetch(FetchDescriptor<WaterLog>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == del }))
            if !delLogs.isEmpty {
                try await client.from("water_logs").delete()
                    .in("id", values: delLogs.map(\.id.uuidString)).execute()
                delLogs.forEach { modelContext.delete($0) }
            }

            // Containers
            let upContainers = try modelContext.fetch(FetchDescriptor<WaterContainer>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upContainers.isEmpty {
                try await client.from("water_containers").upsert(upContainers.map(WaterContainerRecord.init)).execute()
                upContainers.forEach { $0.syncState = .synced }
            }
            let delContainers = try modelContext.fetch(FetchDescriptor<WaterContainer>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == del }))
            if !delContainers.isEmpty {
                try await client.from("water_containers").delete()
                    .in("id", values: delContainers.map(\.id.uuidString)).execute()
                delContainers.forEach { modelContext.delete($0) }
            }

            // Target
            let upTargets = try modelContext.fetch(FetchDescriptor<WaterTarget>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upTargets.isEmpty {
                try await client.from("water_targets").upsert(upTargets.map(WaterTargetRecord.init)).execute()
                upTargets.forEach { $0.syncState = .synced }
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
            // Logs within the window
            let remoteLogs: [WaterLogRecord] = try await client.from("water_logs")
                .select()
                .eq("user_id", value: uid)
                .gte("logged_at", value: ISO8601DateFormatter().string(from: windowStart))
                .execute().value

            let localLogs = try modelContext.fetch(FetchDescriptor<WaterLog>(
                predicate: #Predicate { $0.userID == uid && $0.loggedAt >= windowStart }))
            let localByID = Dictionary(uniqueKeysWithValues: localLogs.map { ($0.id, $0) })
            let remoteIDs = Set(remoteLogs.map(\.id))

            for record in remoteLogs {
                if let local = localByID[record.id] {
                    if local.syncState == .synced {
                        local.amountML = record.amountML
                        local.containerPreset = record.containerPreset
                        local.loggedAt = record.loggedAt
                    }
                } else {
                    modelContext.insert(WaterLog(
                        id: record.id, userID: record.userID, amountML: record.amountML,
                        containerPreset: record.containerPreset, loggedAt: record.loggedAt,
                        syncState: .synced))
                }
            }
            // Synced locally but gone remotely → deleted on another device.
            for local in localLogs where local.syncStateRaw == synced && !remoteIDs.contains(local.id) {
                modelContext.delete(local)
            }

            // Containers (full set)
            let remoteContainers: [WaterContainerRecord] = try await client.from("water_containers")
                .select().eq("user_id", value: uid).execute().value
            let localContainers = try modelContext.fetch(FetchDescriptor<WaterContainer>(
                predicate: #Predicate { $0.userID == uid }))
            let localContainersByID = Dictionary(uniqueKeysWithValues: localContainers.map { ($0.id, $0) })
            let remoteContainerIDs = Set(remoteContainers.map(\.id))

            for record in remoteContainers {
                if let local = localContainersByID[record.id] {
                    if local.syncState == .synced {
                        local.name = record.name
                        local.amountML = record.amountML
                    }
                } else {
                    modelContext.insert(WaterContainer(
                        id: record.id, userID: record.userID, name: record.name,
                        amountML: record.amountML, syncState: .synced))
                }
            }
            for local in localContainers where local.syncStateRaw == synced && !remoteContainerIDs.contains(local.id) {
                modelContext.delete(local)
            }

            // Target (0 or 1 row)
            let remoteTargets: [WaterTargetRecord] = try await client.from("water_targets")
                .select().eq("user_id", value: uid).limit(1).execute().value
            if let record = remoteTargets.first {
                if let local = fetchTarget() {
                    if local.syncState == .synced { local.dailyGoalML = record.dailyGoalML }
                } else {
                    modelContext.insert(WaterTarget(
                        id: record.id, userID: record.userID,
                        dailyGoalML: record.dailyGoalML, syncState: .synced))
                }
            }

            try modelContext.save()
            await seedDefaultsIfNeeded()
        } catch {
            // Offline: local cache carries the UI.
        }
    }

    /// First launch ever (no containers or target anywhere): seed sensible
    /// defaults locally and push them.
    private func seedDefaultsIfNeeded() async {
        let uid = userID
        let anyContainers = (try? modelContext.fetchCount(FetchDescriptor<WaterContainer>(
            predicate: #Predicate { $0.userID == uid }))) ?? 0
        let hasTarget = fetchTarget() != nil

        var seeded = false
        if anyContainers == 0 {
            modelContext.insert(WaterContainer(userID: uid, name: "Glass", amountML: Self.ml(fromOz: 8)))
            modelContext.insert(WaterContainer(userID: uid, name: "Bottle", amountML: Self.ml(fromOz: 17)))
            modelContext.insert(WaterContainer(userID: uid, name: "Jug", amountML: Self.ml(fromOz: 32)))
            seeded = true
        }
        if !hasTarget {
            modelContext.insert(WaterTarget(userID: uid, dailyGoalML: Self.defaultGoalML))
            seeded = true
        }
        if seeded {
            try? modelContext.save()
            await pushPending()
        }
    }

    // MARK: - Local fetch helpers

    private func fetchTarget() -> WaterTarget? {
        let uid = userID
        let descriptor = FetchDescriptor<WaterTarget>(predicate: #Predicate { $0.userID == uid })
        return ((try? modelContext.fetch(descriptor)) ?? []).first
    }

    private func saveAndRefresh() {
        try? modelContext.save()
        refreshFromLocal()
    }

    private func refreshFromLocal() {
        let uid = userID
        let deleted = SyncState.pendingDelete.rawValue
        let dayStart = Calendar.current.startOfDay(for: .now)

        let logDescriptor = FetchDescriptor<WaterLog>(
            predicate: #Predicate { $0.userID == uid && $0.loggedAt >= dayStart && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        todayLogs = (try? modelContext.fetch(logDescriptor)) ?? []

        let containerDescriptor = FetchDescriptor<WaterContainer>(
            predicate: #Predicate { $0.userID == uid && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.amountML)])
        containers = (try? modelContext.fetch(containerDescriptor)) ?? []

        goalML = fetchTarget()?.dailyGoalML ?? Self.defaultGoalML
    }
}
