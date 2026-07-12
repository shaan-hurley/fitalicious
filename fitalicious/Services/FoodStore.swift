//
//  FoodStore.swift
//  fitalicious
//
//  Same offline-first pattern as WaterStore. Extra wrinkle: `foods` is a
//  shared catalog with unique (source, external_id) — two devices can cache
//  the same product under different UUIDs, so external foods push with
//  ignoreDuplicates and then reconcile to the canonical remote id.
//
//  Push order respects FKs: foods → meals → meal_items → food_logs → targets.
//

import Foundation
import Observation
import SwiftData
import Supabase

@Observable
@MainActor
final class FoodStore {
    static let defaultTarget = (calories: 2200.0, protein: 180.0, carbs: 220.0, fat: 70.0)
    private static let pullWindowDays = 30

    private let modelContext: ModelContext
    let userID: UUID

    private(set) var todayLogs: [FoodLogEntry] = []
    private(set) var foodsByID: [UUID: FoodItem] = [:]
    private(set) var meals: [SavedMeal] = []
    private(set) var mealItemsByMealID: [UUID: [SavedMealItem]] = [:]
    private(set) var target: NutritionTargetLocal?
    private(set) var isSyncing = false

    init(modelContext: ModelContext, userID: UUID) {
        self.modelContext = modelContext
        self.userID = userID
        refreshFromLocal()
    }

    // MARK: - Derived

    var targetMacros: MacroTotals {
        guard let target else {
            return MacroTotals(kcal: Self.defaultTarget.calories, protein: Self.defaultTarget.protein,
                               carbs: Self.defaultTarget.carbs, fat: Self.defaultTarget.fat)
        }
        return MacroTotals(kcal: target.calories, protein: target.proteinG,
                           carbs: target.carbsG, fat: target.fatG)
    }

    var todayTotals: MacroTotals {
        var totals = MacroTotals()
        for entry in todayLogs { totals += macros(for: entry) }
        return totals
    }

    var caloriesRemaining: Int { max(0, Int(targetMacros.kcal - todayTotals.kcal)) }
    var caloriesProgress: Double { targetMacros.kcal > 0 ? todayTotals.kcal / targetMacros.kcal : 0 }

    func logs(in slot: MealSlot) -> [FoodLogEntry] {
        todayLogs.filter { $0.mealSlotRaw == slot.rawValue }
    }

    func macros(for entry: FoodLogEntry) -> MacroTotals {
        if let kcal = entry.quickAddCalories {
            return MacroTotals(kcal: kcal, protein: entry.quickAddProtein ?? 0,
                               carbs: entry.quickAddCarbs ?? 0, fat: entry.quickAddFat ?? 0)
        }
        if let foodID = entry.foodID, let food = foodsByID[foodID], let grams = entry.quantityGrams {
            return per100Macros(of: food) * (grams / 100)
        }
        if let mealID = entry.mealID {
            return mealMacros(mealID: mealID)
        }
        return MacroTotals()
    }

    func mealMacros(mealID: UUID) -> MacroTotals {
        var totals = MacroTotals()
        for item in mealItemsByMealID[mealID] ?? [] {
            if let food = foodsByID[item.foodID] {
                totals += per100Macros(of: food) * (item.quantityGrams / 100)
            }
        }
        return totals
    }

    private func per100Macros(of food: FoodItem) -> MacroTotals {
        MacroTotals(kcal: food.caloriesPer100g, protein: food.proteinPer100g,
                    carbs: food.carbsPer100g, fat: food.fatPer100g)
    }

    func displayName(for entry: FoodLogEntry) -> String {
        if let foodID = entry.foodID, let food = foodsByID[foodID] { return food.name }
        if let mealID = entry.mealID, let meal = meals.first(where: { $0.id == mealID }) { return meal.name }
        return "Quick add"
    }

    /// Custom foods + previously used external foods, for offline search.
    var cachedFoods: [FoodItem] {
        foodsByID.values.sorted { $0.name < $1.name }
    }

    // MARK: - Mutations

    /// Cache-or-reuse a search result as a FoodItem, then log it.
    func log(result: FoodSearchResult, grams: Double, slot: MealSlot) {
        let food = ensureCached(result: result)
        modelContext.insert(FoodLogEntry(
            userID: userID, foodID: food.id, quantityGrams: grams, mealSlot: slot))
        saveAndRefresh()
        Task { await sync() }
    }

    func log(food: FoodItem, grams: Double, slot: MealSlot) {
        modelContext.insert(FoodLogEntry(
            userID: userID, foodID: food.id, quantityGrams: grams, mealSlot: slot))
        saveAndRefresh()
        Task { await sync() }
    }

    func quickAdd(kcal: Double, protein: Double?, carbs: Double?, fat: Double?, slot: MealSlot) {
        modelContext.insert(FoodLogEntry(
            userID: userID, quickAddCalories: kcal, quickAddProtein: protein,
            quickAddCarbs: carbs, quickAddFat: fat, mealSlot: slot))
        saveAndRefresh()
        Task { await sync() }
    }

    func log(meal: SavedMeal, slot: MealSlot) {
        modelContext.insert(FoodLogEntry(userID: userID, mealID: meal.id, mealSlot: slot))
        saveAndRefresh()
        Task { await sync() }
    }

    func deleteLog(_ entry: FoodLogEntry) {
        entry.syncState = .pendingDelete
        saveAndRefresh()
        Task { await sync() }
    }

    func createCustomFood(name: String, brand: String?, kcal: Double, protein: Double,
                          carbs: Double, fat: Double, barcode: String?) -> FoodItem {
        let food = FoodItem(
            source: .custom, name: name, brand: brand, barcode: barcode,
            caloriesPer100g: kcal, proteinPer100g: protein, carbsPer100g: carbs,
            fatPer100g: fat, createdBy: userID)
        modelContext.insert(food)
        saveAndRefresh()
        Task { await sync() }
        return food
    }

    func createMeal(name: String, items: [(food: FoodItem, grams: Double)]) {
        let meal = SavedMeal(userID: userID, name: name)
        modelContext.insert(meal)
        for item in items {
            modelContext.insert(SavedMealItem(mealID: meal.id, foodID: item.food.id, quantityGrams: item.grams))
        }
        saveAndRefresh()
        Task { await sync() }
    }

    func deleteMeal(_ meal: SavedMeal) {
        meal.syncState = .pendingDelete
        for item in mealItemsByMealID[meal.id] ?? [] { item.syncState = .pendingDelete }
        saveAndRefresh()
        Task { await sync() }
    }

    func setTarget(calories: Double, protein: Double, carbs: Double, fat: Double) {
        let today = Calendar.current.startOfDay(for: .now)
        if let target, Calendar.current.isDate(target.effectiveDate, inSameDayAs: today) {
            target.calories = calories
            target.proteinG = protein
            target.carbsG = carbs
            target.fatG = fat
            target.syncState = .pendingUpsert
        } else {
            modelContext.insert(NutritionTargetLocal(
                userID: userID, calories: calories, proteinG: protein,
                carbsG: carbs, fatG: fat, effectiveDate: today))
        }
        saveAndRefresh()
        Task { await sync() }
    }

    /// Reuse an existing cached row for this external product if we have one.
    private func ensureCached(result: FoodSearchResult) -> FoodItem {
        let source = result.source.rawValue
        let externalID = result.externalID
        let descriptor = FetchDescriptor<FoodItem>(
            predicate: #Predicate { $0.sourceRaw == source && $0.externalID == externalID })
        if let existing = ((try? modelContext.fetch(descriptor)) ?? []).first {
            return existing
        }
        let food = FoodItem(
            source: result.source, externalID: result.externalID, name: result.name,
            brand: result.brand, barcode: result.barcode,
            caloriesPer100g: result.caloriesPer100g, proteinPer100g: result.proteinPer100g,
            carbsPer100g: result.carbsPer100g, fatPer100g: result.fatPer100g, createdBy: userID)
        modelContext.insert(food)
        return food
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
            // 1. Foods (FK parent of everything)
            let upFoods = try modelContext.fetch(FetchDescriptor<FoodItem>(
                predicate: #Predicate { $0.syncStateRaw == up }))
            for food in upFoods {
                try await pushFood(food)
            }

            // 2. Meals
            let upMeals = try modelContext.fetch(FetchDescriptor<SavedMeal>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upMeals.isEmpty {
                try await client.from("meals").upsert(upMeals.map(MealRecord.init)).execute()
                upMeals.forEach { $0.syncState = .synced }
            }

            // 3. Meal items
            let upMealItems = try modelContext.fetch(FetchDescriptor<SavedMealItem>(
                predicate: #Predicate { $0.syncStateRaw == up }))
            if !upMealItems.isEmpty {
                try await client.from("meal_items").upsert(upMealItems.map(MealItemRecord.init)).execute()
                upMealItems.forEach { $0.syncState = .synced }
            }

            // 4. Food logs
            let upLogs = try modelContext.fetch(FetchDescriptor<FoodLogEntry>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upLogs.isEmpty {
                try await client.from("food_logs").upsert(upLogs.map(FoodLogRecord.init)).execute()
                upLogs.forEach { $0.syncState = .synced }
            }

            // 5. Targets
            let upTargets = try modelContext.fetch(FetchDescriptor<NutritionTargetLocal>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == up }))
            if !upTargets.isEmpty {
                try await client.from("nutrition_targets")
                    .upsert(upTargets.map(NutritionTargetRecord.init), onConflict: "user_id,effective_date")
                    .execute()
                upTargets.forEach { $0.syncState = .synced }
            }

            // Deletes (children before parents)
            let delLogs = try modelContext.fetch(FetchDescriptor<FoodLogEntry>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == del }))
            if !delLogs.isEmpty {
                try await client.from("food_logs").delete()
                    .in("id", values: delLogs.map(\.id.uuidString)).execute()
                delLogs.forEach { modelContext.delete($0) }
            }

            let delMealItems = try modelContext.fetch(FetchDescriptor<SavedMealItem>(
                predicate: #Predicate { $0.syncStateRaw == del }))
            if !delMealItems.isEmpty {
                try await client.from("meal_items").delete()
                    .in("id", values: delMealItems.map(\.id.uuidString)).execute()
                delMealItems.forEach { modelContext.delete($0) }
            }

            let delMeals = try modelContext.fetch(FetchDescriptor<SavedMeal>(
                predicate: #Predicate { $0.userID == uid && $0.syncStateRaw == del }))
            if !delMeals.isEmpty {
                try await client.from("meals").delete()
                    .in("id", values: delMeals.map(\.id.uuidString)).execute()
                delMeals.forEach { modelContext.delete($0) }
            }

            try modelContext.save()
        } catch {
            // Offline or server error: rows stay pending, next sync retries.
        }
    }

    /// External foods can already exist remotely under a different UUID
    /// (unique source+external_id). Insert with ignoreDuplicates, then adopt
    /// the canonical remote id if it differs.
    private func pushFood(_ food: FoodItem) async throws {
        if let externalID = food.externalID {
            try await client.from("foods")
                .upsert(FoodRecord(food), onConflict: "source,external_id", ignoreDuplicates: true)
                .execute()
            let canonical: [FoodRecord] = try await client.from("foods")
                .select().eq("source", value: food.sourceRaw)
                .eq("external_id", value: externalID).limit(1).execute().value
            if let remote = canonical.first, remote.id != food.id {
                remapFood(localID: food.id, to: remote.id)
                return
            }
        } else {
            try await client.from("foods").upsert(FoodRecord(food)).execute()
        }
        food.syncState = .synced
    }

    /// Point local references at the canonical remote food id, then replace
    /// the local cache row.
    private func remapFood(localID: UUID, to remoteID: UUID) {
        let logs = (try? modelContext.fetch(FetchDescriptor<FoodLogEntry>(
            predicate: #Predicate { $0.foodID == localID }))) ?? []
        logs.forEach { $0.foodID = remoteID }
        let items = (try? modelContext.fetch(FetchDescriptor<SavedMealItem>(
            predicate: #Predicate { $0.foodID == localID }))) ?? []
        items.forEach { $0.foodID = remoteID }

        let local = (try? modelContext.fetch(FetchDescriptor<FoodItem>(
            predicate: #Predicate { $0.id == localID }))) ?? []
        let existingRemote = (try? modelContext.fetch(FetchDescriptor<FoodItem>(
            predicate: #Predicate { $0.id == remoteID }))) ?? []

        if let localFood = local.first {
            if existingRemote.isEmpty {
                localFood.id = remoteID
                localFood.syncState = .synced
            } else {
                modelContext.delete(localFood)
            }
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
            // Logs in window
            let remoteLogs: [FoodLogRecord] = try await client.from("food_logs")
                .select()
                .eq("user_id", value: uid)
                .gte("logged_at", value: ISO8601DateFormatter().string(from: windowStart))
                .execute().value

            let localLogs = try modelContext.fetch(FetchDescriptor<FoodLogEntry>(
                predicate: #Predicate { $0.userID == uid && $0.loggedAt >= windowStart }))
            let localLogsByID = Dictionary(uniqueKeysWithValues: localLogs.map { ($0.id, $0) })
            let remoteLogIDs = Set(remoteLogs.map(\.id))

            for record in remoteLogs {
                if let local = localLogsByID[record.id] {
                    if local.syncState == .synced {
                        local.foodID = record.foodID
                        local.mealID = record.mealID
                        local.quantityGrams = record.quantityGrams
                        local.quickAddCalories = record.quickAddCalories
                        local.quickAddProtein = record.quickAddProtein
                        local.quickAddCarbs = record.quickAddCarbs
                        local.quickAddFat = record.quickAddFat
                        local.loggedAt = record.loggedAt
                        local.mealSlotRaw = record.mealSlot
                    }
                } else {
                    modelContext.insert(FoodLogEntry(
                        id: record.id, userID: record.userID, foodID: record.foodID,
                        mealID: record.mealID, quantityGrams: record.quantityGrams,
                        quickAddCalories: record.quickAddCalories,
                        quickAddProtein: record.quickAddProtein,
                        quickAddCarbs: record.quickAddCarbs,
                        quickAddFat: record.quickAddFat, loggedAt: record.loggedAt,
                        mealSlot: MealSlot(rawValue: record.mealSlot) ?? .snack,
                        syncState: .synced))
                }
            }
            for local in localLogs where local.syncStateRaw == synced && !remoteLogIDs.contains(local.id) {
                modelContext.delete(local)
            }

            // Meals + items (full set)
            let remoteMeals: [MealRecord] = try await client.from("meals")
                .select().eq("user_id", value: uid).execute().value
            let localMeals = try modelContext.fetch(FetchDescriptor<SavedMeal>(
                predicate: #Predicate { $0.userID == uid }))
            let localMealsByID = Dictionary(uniqueKeysWithValues: localMeals.map { ($0.id, $0) })
            let remoteMealIDs = Set(remoteMeals.map(\.id))

            for record in remoteMeals {
                if let local = localMealsByID[record.id] {
                    if local.syncState == .synced { local.name = record.name }
                } else {
                    modelContext.insert(SavedMeal(
                        id: record.id, userID: record.userID, name: record.name,
                        createdAt: record.createdAt, syncState: .synced))
                }
            }
            for local in localMeals where local.syncStateRaw == synced && !remoteMealIDs.contains(local.id) {
                modelContext.delete(local)
            }

            let remoteItems: [MealItemRecord] = try await client.from("meal_items")
                .select().execute().value
            let localItems = try modelContext.fetch(FetchDescriptor<SavedMealItem>(predicate: nil))
            let localItemsByID = Dictionary(uniqueKeysWithValues: localItems.map { ($0.id, $0) })
            let remoteItemIDs = Set(remoteItems.map(\.id))

            for record in remoteItems {
                if let local = localItemsByID[record.id] {
                    if local.syncState == .synced {
                        local.quantityGrams = record.quantityGrams
                        local.foodID = record.foodID
                    }
                } else {
                    modelContext.insert(SavedMealItem(
                        id: record.id, mealID: record.mealID, foodID: record.foodID,
                        quantityGrams: record.quantityGrams, syncState: .synced))
                }
            }
            for local in localItems where local.syncStateRaw == synced && !remoteItemIDs.contains(local.id) {
                modelContext.delete(local)
            }

            // Targets (all — cheap table)
            let remoteTargets: [NutritionTargetRecord] = try await client.from("nutrition_targets")
                .select().eq("user_id", value: uid).execute().value
            let localTargets = try modelContext.fetch(FetchDescriptor<NutritionTargetLocal>(
                predicate: #Predicate { $0.userID == uid }))
            let localTargetsByID = Dictionary(uniqueKeysWithValues: localTargets.map { ($0.id, $0) })
            for record in remoteTargets {
                if let local = localTargetsByID[record.id] {
                    if local.syncState == .synced {
                        local.calories = record.calories
                        local.proteinG = record.proteinG
                        local.carbsG = record.carbsG
                        local.fatG = record.fatG
                    }
                } else {
                    modelContext.insert(NutritionTargetLocal(
                        id: record.id, userID: record.userID, calories: record.calories,
                        proteinG: record.proteinG, carbsG: record.carbsG, fatG: record.fatG,
                        isAutoCalculated: record.isAutoCalculated,
                        effectiveDate: record.effectiveDateValue, syncState: .synced))
                }
            }

            try modelContext.save()

            // Foods referenced by anything we now hold, plus own custom foods
            await pullFoods()
            try modelContext.save()
        } catch {
            // Offline: local cache carries the UI.
        }
    }

    private func pullFoods() async {
        let uid = userID
        do {
            var neededIDs = Set<UUID>()
            let logs = (try? modelContext.fetch(FetchDescriptor<FoodLogEntry>(
                predicate: #Predicate { $0.userID == uid }))) ?? []
            logs.compactMap(\.foodID).forEach { neededIDs.insert($0) }
            let items = (try? modelContext.fetch(FetchDescriptor<SavedMealItem>(predicate: nil))) ?? []
            items.forEach { neededIDs.insert($0.foodID) }

            let cached = Set(((try? modelContext.fetch(FetchDescriptor<FoodItem>(predicate: nil))) ?? []).map(\.id))
            let missing = neededIDs.subtracting(cached)

            var records: [FoodRecord] = []
            if !missing.isEmpty {
                let byID: [FoodRecord] = try await client.from("foods")
                    .select().in("id", values: missing.map(\.uuidString)).execute().value
                records += byID
            }
            let custom: [FoodRecord] = try await client.from("foods")
                .select().eq("created_by", value: uid).eq("source", value: "custom").execute().value
            records += custom

            for record in records where !cached.contains(record.id) {
                modelContext.insert(FoodItem(
                    id: record.id, source: FoodSource(rawValue: record.source) ?? .custom,
                    externalID: record.externalID, name: record.name, brand: record.brand,
                    barcode: record.barcode, caloriesPer100g: record.caloriesPer100g,
                    proteinPer100g: record.proteinPer100g, carbsPer100g: record.carbsPer100g,
                    fatPer100g: record.fatPer100g, createdBy: record.createdBy, syncState: .synced))
            }
        } catch {
            // Missing foods just render as unresolved until next sync.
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
        let dayStart = Calendar.current.startOfDay(for: .now)

        let logDescriptor = FetchDescriptor<FoodLogEntry>(
            predicate: #Predicate { $0.userID == uid && $0.loggedAt >= dayStart && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.loggedAt)])
        todayLogs = (try? modelContext.fetch(logDescriptor)) ?? []

        let foods = (try? modelContext.fetch(FetchDescriptor<FoodItem>(predicate: nil))) ?? []
        foodsByID = Dictionary(uniqueKeysWithValues: foods.map { ($0.id, $0) })

        let mealDescriptor = FetchDescriptor<SavedMeal>(
            predicate: #Predicate { $0.userID == uid && $0.syncStateRaw != deleted },
            sortBy: [SortDescriptor(\.name)])
        meals = (try? modelContext.fetch(mealDescriptor)) ?? []

        let items = (try? modelContext.fetch(FetchDescriptor<SavedMealItem>(
            predicate: #Predicate { $0.syncStateRaw != deleted }))) ?? []
        mealItemsByMealID = Dictionary(grouping: items, by: \.mealID)

        let targetDescriptor = FetchDescriptor<NutritionTargetLocal>(
            predicate: #Predicate { $0.userID == uid },
            sortBy: [SortDescriptor(\.effectiveDate, order: .reverse)])
        let targets = (try? modelContext.fetch(targetDescriptor)) ?? []
        target = targets.first { $0.effectiveDate <= .now } ?? targets.last
    }
}
