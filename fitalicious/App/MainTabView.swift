//
//  MainTabView.swift
//  fitalicious
//
//  Root navigation: 5 tabs. Wellness (sleep/mood/steps/supplements) lives
//  inside Body; Settings hangs off the Today avatar button. Domain stores
//  are created here (they need the signed-in user + model context) and
//  injected into the environment.
//

import SwiftUI
import SwiftData
import Supabase

struct MainTabView: View {
    let user: User
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var waterStore: WaterStore?
    @State private var foodStore: FoodStore?
    @State private var workoutStore: WorkoutStore?

    var body: some View {
        Group {
            if let waterStore, let foodStore, let workoutStore {
                TabView {
                    Tab("Today", systemImage: "square.grid.2x2.fill") {
                        TodayView(user: user)
                    }
                    Tab("Food", systemImage: "fork.knife") {
                        FoodView()
                    }
                    Tab("Workouts", systemImage: "dumbbell.fill") {
                        WorkoutsView()
                    }
                    Tab("Water", systemImage: "drop.fill") {
                        WaterView()
                    }
                    Tab("Body", systemImage: "figure.arms.open") {
                        BodyView()
                    }
                }
                .tint(.ember)
                .environment(waterStore)
                .environment(foodStore)
                .environment(workoutStore)
            } else {
                Color.coal.ignoresSafeArea()
            }
        }
        .task {
            if waterStore == nil {
                let water = WaterStore(modelContext: modelContext, userID: user.id)
                let food = FoodStore(modelContext: modelContext, userID: user.id)
                let workout = WorkoutStore(modelContext: modelContext, userID: user.id)
                waterStore = water           // local cache renders immediately
                foodStore = food
                workoutStore = workout
                async let waterSync: Void = water.sync()   // network catch-up
                async let foodSync: Void = food.sync()
                async let workoutSync: Void = workout.sync()
                _ = await (waterSync, foodSync, workoutSync)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let waterStore, let foodStore, let workoutStore {
                Task { await waterStore.sync() }
                Task { await foodStore.sync() }
                Task { await workoutStore.sync() }
            }
        }
    }
}
