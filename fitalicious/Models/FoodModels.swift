//
//  FoodModels.swift
//  fitalicious
//
//  SwiftData mirrors of the food tables. FoodItem caches rows from the
//  shared `foods` catalog (external foods get cached on first log; custom
//  foods originate here). Same syncState pattern as Water.
//

import Foundation
import SwiftData

enum FoodSource: String {
    case usda
    case openfoodfacts
    case custom
}

enum MealSlot: String, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snack

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Sensible default based on time of day.
    static func current(at date: Date = .now) -> MealSlot {
        switch Calendar.current.component(.hour, from: date) {
        case ..<11: .breakfast
        case ..<15: .lunch
        case ..<21: .dinner
        default: .snack
        }
    }
}

@Model
final class FoodItem {
    @Attribute(.unique) var id: UUID
    var sourceRaw: String
    var externalID: String?
    var name: String
    var brand: String?
    var barcode: String?
    var caloriesPer100g: Double
    var proteinPer100g: Double
    var carbsPer100g: Double
    var fatPer100g: Double
    var createdBy: UUID?
    var syncStateRaw: Int

    var source: FoodSource { FoodSource(rawValue: sourceRaw) ?? .custom }
    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        source: FoodSource,
        externalID: String? = nil,
        name: String,
        brand: String? = nil,
        barcode: String? = nil,
        caloriesPer100g: Double,
        proteinPer100g: Double,
        carbsPer100g: Double,
        fatPer100g: Double,
        createdBy: UUID? = nil,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.sourceRaw = source.rawValue
        self.externalID = externalID
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.caloriesPer100g = caloriesPer100g
        self.proteinPer100g = proteinPer100g
        self.carbsPer100g = carbsPer100g
        self.fatPer100g = fatPer100g
        self.createdBy = createdBy
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class FoodLogEntry {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var foodID: UUID?
    var mealID: UUID?
    var quantityGrams: Double?
    var quickAddCalories: Double?
    var quickAddProtein: Double?
    var quickAddCarbs: Double?
    var quickAddFat: Double?
    var loggedAt: Date
    var mealSlotRaw: String
    var syncStateRaw: Int

    var mealSlot: MealSlot { MealSlot(rawValue: mealSlotRaw) ?? .snack }
    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        foodID: UUID? = nil,
        mealID: UUID? = nil,
        quantityGrams: Double? = nil,
        quickAddCalories: Double? = nil,
        quickAddProtein: Double? = nil,
        quickAddCarbs: Double? = nil,
        quickAddFat: Double? = nil,
        loggedAt: Date = .now,
        mealSlot: MealSlot,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.foodID = foodID
        self.mealID = mealID
        self.quantityGrams = quantityGrams
        self.quickAddCalories = quickAddCalories
        self.quickAddProtein = quickAddProtein
        self.quickAddCarbs = quickAddCarbs
        self.quickAddFat = quickAddFat
        self.loggedAt = loggedAt
        self.mealSlotRaw = mealSlot.rawValue
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class SavedMeal {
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
final class SavedMealItem {
    @Attribute(.unique) var id: UUID
    var mealID: UUID
    var foodID: UUID
    var quantityGrams: Double
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        mealID: UUID,
        foodID: UUID,
        quantityGrams: Double,
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.mealID = mealID
        self.foodID = foodID
        self.quantityGrams = quantityGrams
        self.syncStateRaw = syncState.rawValue
    }
}

@Model
final class NutritionTargetLocal {
    @Attribute(.unique) var id: UUID
    var userID: UUID
    var calories: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var isAutoCalculated: Bool
    /// Day the target takes effect (stored as start-of-day).
    var effectiveDate: Date
    var syncStateRaw: Int

    var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .synced }
        set { syncStateRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        userID: UUID,
        calories: Double,
        proteinG: Double,
        carbsG: Double,
        fatG: Double,
        isAutoCalculated: Bool = false,
        effectiveDate: Date = Calendar.current.startOfDay(for: .now),
        syncState: SyncState = .pendingUpsert
    ) {
        self.id = id
        self.userID = userID
        self.calories = calories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.isAutoCalculated = isAutoCalculated
        self.effectiveDate = effectiveDate
        self.syncStateRaw = syncState.rawValue
    }
}

/// Simple macro accumulator used for day totals and per-entry math.
struct MacroTotals {
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0

    static func += (lhs: inout MacroTotals, rhs: MacroTotals) {
        lhs.kcal += rhs.kcal
        lhs.protein += rhs.protein
        lhs.carbs += rhs.carbs
        lhs.fat += rhs.fat
    }

    static func * (lhs: MacroTotals, factor: Double) -> MacroTotals {
        MacroTotals(kcal: lhs.kcal * factor, protein: lhs.protein * factor,
                    carbs: lhs.carbs * factor, fat: lhs.fat * factor)
    }
}
