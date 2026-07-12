//
//  FoodRecords.swift
//  fitalicious
//
//  Codable wire types for the food tables.
//

import Foundation

struct FoodRecord: Codable {
    let id: UUID
    let source: String
    let externalID: String?
    let name: String
    let brand: String?
    let barcode: String?
    let caloriesPer100g: Double
    let proteinPer100g: Double
    let carbsPer100g: Double
    let fatPer100g: Double
    let createdBy: UUID?

    enum CodingKeys: String, CodingKey {
        case id, source, name, brand, barcode
        case externalID = "external_id"
        case caloriesPer100g = "calories_per_100g"
        case proteinPer100g = "protein_per_100g"
        case carbsPer100g = "carbs_per_100g"
        case fatPer100g = "fat_per_100g"
        case createdBy = "created_by"
    }

    init(_ model: FoodItem) {
        id = model.id
        source = model.sourceRaw
        externalID = model.externalID
        name = model.name
        brand = model.brand
        barcode = model.barcode
        caloriesPer100g = model.caloriesPer100g
        proteinPer100g = model.proteinPer100g
        carbsPer100g = model.carbsPer100g
        fatPer100g = model.fatPer100g
        createdBy = model.createdBy
    }
}

struct FoodLogRecord: Codable {
    let id: UUID
    let userID: UUID
    let foodID: UUID?
    let mealID: UUID?
    let quantityGrams: Double?
    let quickAddCalories: Double?
    let quickAddProtein: Double?
    let quickAddCarbs: Double?
    let quickAddFat: Double?
    let loggedAt: Date
    let mealSlot: String

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case foodID = "food_id"
        case mealID = "meal_id"
        case quantityGrams = "quantity_grams"
        case quickAddCalories = "quick_add_calories"
        case quickAddProtein = "quick_add_protein"
        case quickAddCarbs = "quick_add_carbs"
        case quickAddFat = "quick_add_fat"
        case loggedAt = "logged_at"
        case mealSlot = "meal_slot"
    }

    init(_ model: FoodLogEntry) {
        id = model.id
        userID = model.userID
        foodID = model.foodID
        mealID = model.mealID
        quantityGrams = model.quantityGrams
        quickAddCalories = model.quickAddCalories
        quickAddProtein = model.quickAddProtein
        quickAddCarbs = model.quickAddCarbs
        quickAddFat = model.quickAddFat
        loggedAt = model.loggedAt
        mealSlot = model.mealSlotRaw
    }
}

struct MealRecord: Codable {
    let id: UUID
    let userID: UUID
    let name: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name
        case userID = "user_id"
        case createdAt = "created_at"
    }

    init(_ model: SavedMeal) {
        id = model.id
        userID = model.userID
        name = model.name
        createdAt = model.createdAt
    }
}

struct MealItemRecord: Codable {
    let id: UUID
    let mealID: UUID
    let foodID: UUID
    let quantityGrams: Double

    enum CodingKeys: String, CodingKey {
        case id
        case mealID = "meal_id"
        case foodID = "food_id"
        case quantityGrams = "quantity_grams"
    }

    init(_ model: SavedMealItem) {
        id = model.id
        mealID = model.mealID
        foodID = model.foodID
        quantityGrams = model.quantityGrams
    }
}

struct NutritionTargetRecord: Codable {
    let id: UUID
    let userID: UUID
    let calories: Double
    let proteinG: Double
    let carbsG: Double
    let fatG: Double
    let isAutoCalculated: Bool
    /// `date` column — sent/received as "yyyy-MM-dd" to avoid timestamp
    /// decoding ambiguity.
    let effectiveDate: String

    enum CodingKeys: String, CodingKey {
        case id, calories
        case userID = "user_id"
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case isAutoCalculated = "is_auto_calculated"
        case effectiveDate = "effective_date"
    }

    init(_ model: NutritionTargetLocal) {
        id = model.id
        userID = model.userID
        calories = model.calories
        proteinG = model.proteinG
        carbsG = model.carbsG
        fatG = model.fatG
        isAutoCalculated = model.isAutoCalculated
        effectiveDate = Self.dayFormatter.string(from: model.effectiveDate)
    }

    static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter
    }()

    var effectiveDateValue: Date {
        Self.dayFormatter.date(from: effectiveDate) ?? .distantPast
    }
}
