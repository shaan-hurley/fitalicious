//
//  TodayView.swift
//  fitalicious
//
//  Home dashboard: one glance at every domain. Domains that aren't built
//  yet get designed empty states, not blank space.
//

import SwiftUI
import Supabase

struct TodayView: View {
    let user: User
    @Environment(WaterStore.self) private var water
    @Environment(FoodStore.self) private var food
    @Environment(WorkoutStore.self) private var workouts
    @State private var showSettings = false

    private var firstName: String {
        if let name = user.userMetadata["display_name"]?.stringValue,
           !name.isEmpty {
            return name.components(separatedBy: " ").first ?? name
        }
        return user.email?.components(separatedBy: "@").first ?? "Lifter"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header

                    waterSummaryCard

                    caloriesSummaryCard

                    workoutSummaryCard

                    EmptyDomainCard(
                        icon: "moon.zzz.fill",
                        title: "Body & rest",
                        message: "Weight, sleep, steps, and mood roll up here once Body is built.",
                        accent: .steel
                    )
                }
                .padding(Spacing.l)
            }
            .background(Color.coal)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) {
                SettingsView(user: user)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .dsSectionHeader()
                Text(firstName)
                    .font(DSFont.display(36, relativeTo: .largeTitle))
                    .foregroundStyle(Color.chalk)
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.ember.opacity(0.15))
                    Text(firstName.prefix(1).uppercased())
                        .font(DSFont.display(20, relativeTo: .headline))
                        .foregroundStyle(Color.ember)
                }
                .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Profile and settings")
        }
    }

    private var workoutSummaryCard: some View {
        DSCard {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "dumbbell.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.ember)
                    Text("Today's session")
                        .dsSectionHeader()
                }
                if let active = workouts.activeSession {
                    let summary = workouts.summary(for: active)
                    Text("In progress — \(summary.sets) sets · \(summary.exercises) exercises")
                        .dsBody()
                    Text("Resume from the Workouts tab.")
                        .dsCaption()
                } else if let last = workouts.recentSessions.first,
                          Calendar.current.isDateInToday(last.startedAt) {
                    let summary = workouts.summary(for: last)
                    Text("Done — \(summary.sets) sets · \(Int(WorkoutStore.lb(fromKg: summary.volumeKg)).formatted()) lb total")
                        .dsBody()
                    Text("Logged \(last.startedAt.formatted(date: .omitted, time: .shortened)).")
                        .dsCaption()
                } else {
                    Text("Nothing logged yet.")
                        .dsBody()
                    Text("Start a session from the Workouts tab.")
                        .dsCaption()
                }
            }
        }
    }

    private var caloriesSummaryCard: some View {
        DSCard {
            VStack(alignment: .leading, spacing: Spacing.m) {
                StatBlock(
                    label: "Calories left",
                    value: "\(food.caloriesRemaining)",
                    unit: "of \(Int(food.targetMacros.kcal))",
                    tint: .brass,
                    size: .large
                )
                LoadedBar(progress: food.caloriesProgress, tint: .brass, plateHeight: 14)
                Text("P \(Int(food.todayTotals.protein))/\(Int(food.targetMacros.protein))g · C \(Int(food.todayTotals.carbs))/\(Int(food.targetMacros.carbs))g · F \(Int(food.todayTotals.fat))/\(Int(food.targetMacros.fat))g")
                    .font(.footnote)
                    .foregroundStyle(Color.ash)
            }
        }
    }

    private var waterSummaryCard: some View {
        DSCard {
            VStack(alignment: .leading, spacing: Spacing.m) {
                StatBlock(
                    label: "Water",
                    value: "\(water.todayOz)",
                    unit: "of \(water.goalOz) oz",
                    tint: .steel,
                    size: .large
                )
                LoadedBar(progress: water.progress, plateHeight: 14)
                Text(water.progress >= 1
                     ? "Goal hit. \(water.surplusOz > 0 ? "+\(water.surplusOz) oz over." : "Bar loaded.")"
                     : "\(water.remainingOz) oz to go.")
                    .font(.footnote)
                    .foregroundStyle(water.progress >= 1 ? Color.brass : Color.ash)
            }
        }
    }
}
