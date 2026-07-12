//
//  fitaliciousApp.swift
//  fitalicious
//
//  Created by Shaan Hurley on 7/11/26.
//

import SwiftUI
import SwiftData

@main
struct fitaliciousApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [
            WaterLog.self, WaterContainer.self, WaterTarget.self,
            FoodItem.self, FoodLogEntry.self, SavedMeal.self,
            SavedMealItem.self, NutritionTargetLocal.self,
            Exercise.self, Program.self, ProgramDay.self,
            ProgramDayExercise.self, WorkoutSession.self, WorkoutSet.self,
        ])
    }
}
