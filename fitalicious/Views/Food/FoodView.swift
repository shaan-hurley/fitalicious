//
//  FoodView.swift
//  fitalicious
//
//  Daily nutrition: calories-remaining hero with macro bars, and the four
//  meal slots. Macro plate colors: protein ember, carbs steel, fat ash;
//  calories run on brass.
//

import SwiftUI

struct FoodView: View {
    @Environment(FoodStore.self) private var store

    @State private var addSlot: MealSlot?
    @State private var showTargets = false
    @State private var savingMealSlot: MealSlot?
    @State private var newMealName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    ScreenHeader(title: "Food")
                    heroCard
                    ForEach(MealSlot.allCases) { slot in
                        slotSection(slot)
                    }
                }
                .padding(Spacing.l)
            }
            .background(Color.coal)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .refreshable { await store.sync() }
            .sheet(item: $addSlot) { slot in
                AddFoodSheet(slot: slot)
            }
            .sheet(isPresented: $showTargets) {
                TargetsSheet()
            }
            .alert("Save as meal", isPresented: saveMealAlertBinding) {
                TextField("Meal name", text: $newMealName)
                Button("Save") { commitSaveMeal() }
                Button("Cancel", role: .cancel) { savingMealSlot = nil }
            } message: {
                Text("Saves this slot's foods as a reusable meal.")
            }
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        DSCard(padding: Spacing.xl) {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack(alignment: .top) {
                    StatBlock(
                        label: "Calories left",
                        value: "\(store.caloriesRemaining)",
                        unit: "of \(Int(store.targetMacros.kcal))",
                        tint: .brass,
                        size: .hero
                    )
                    Spacer()
                    Button {
                        showTargets = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Color.ash)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.chalk.opacity(0.06)))
                    }
                    .accessibilityLabel("Edit nutrition targets")
                }

                LoadedBar(progress: store.caloriesProgress, tint: .brass)

                HStack(spacing: Spacing.l) {
                    macroMini("Protein", value: store.todayTotals.protein,
                              goal: store.targetMacros.protein, tint: .ember)
                    macroMini("Carbs", value: store.todayTotals.carbs,
                              goal: store.targetMacros.carbs, tint: .steel)
                    macroMini("Fat", value: store.todayTotals.fat,
                              goal: store.targetMacros.fat, tint: .ash)
                }
            }
        }
    }

    private func macroMini(_ label: String, value: Double, goal: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(.caption2)
                .textCase(.uppercase)
                .kerning(0.8)
                .foregroundStyle(Color.ash)
            Text("\(Int(value)) / \(Int(goal))g")
                .font(DSFont.condensed(15, relativeTo: .subheadline))
                .foregroundStyle(Color.chalk)
            LoadedBar(progress: goal > 0 ? value / goal : 0, tint: tint, plateHeight: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Slots

    private func slotSection(_ slot: MealSlot) -> some View {
        let entries = store.logs(in: slot)
        let slotKcal = entries.reduce(0.0) { $0 + store.macros(for: $1).kcal }

        return VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                Text(slot.title)
                    .dsSectionHeader()
                Spacer()
                if slotKcal > 0 {
                    Text("\(Int(slotKcal)) Cal")
                        .font(DSFont.condensed(15, relativeTo: .subheadline))
                        .foregroundStyle(Color.brass)
                }
                if entries.contains(where: { $0.foodID != nil }) {
                    Menu {
                        Button("Save as meal") {
                            newMealName = ""
                            savingMealSlot = slot
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline)
                            .foregroundStyle(Color.ash)
                            .frame(width: 28, height: 28)
                    }
                }
                Button {
                    addSlot = slot
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ember)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.ember.opacity(0.12)))
                }
                .accessibilityLabel("Add to \(slot.title)")
            }

            if entries.isEmpty {
                DSCard {
                    Text("Nothing logged.")
                        .dsCaption()
                }
            } else {
                DSCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            entryRow(entry)
                            if index < entries.count - 1 {
                                Divider()
                                    .overlay(Color.hairline)
                                    .padding(.leading, Spacing.l)
                            }
                        }
                    }
                }
            }
        }
    }

    private func entryRow(_ entry: FoodLogEntry) -> some View {
        let macros = store.macros(for: entry)
        return HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.displayName(for: entry))
                    .dsBody()
                    .lineLimit(1)
                Text(entrySubtitle(entry, macros: macros))
                    .font(.caption)
                    .foregroundStyle(Color.ash)
            }
            Spacer()
            Text("\(Int(macros.kcal))")
                .font(DSFont.condensed(17, relativeTo: .body))
                .foregroundStyle(Color.brass)
            Button {
                store.deleteLog(entry)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ash.opacity(0.7))
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("Delete entry")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
    }

    private func entrySubtitle(_ entry: FoodLogEntry, macros: MacroTotals) -> String {
        var parts: [String] = []
        if let grams = entry.quantityGrams { parts.append("\(Int(grams))g") }
        parts.append("P \(Int(macros.protein)) · C \(Int(macros.carbs)) · F \(Int(macros.fat))")
        return parts.joined(separator: " · ")
    }

    // MARK: - Save-as-meal

    private var saveMealAlertBinding: Binding<Bool> {
        Binding(
            get: { savingMealSlot != nil },
            set: { if !$0 { savingMealSlot = nil } }
        )
    }

    private func commitSaveMeal() {
        guard let slot = savingMealSlot else { return }
        let name = newMealName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { savingMealSlot = nil; return }
        let items: [(food: FoodItem, grams: Double)] = store.logs(in: slot).compactMap { entry in
            guard let foodID = entry.foodID,
                  let food = store.foodsByID[foodID],
                  let grams = entry.quantityGrams else { return nil }
            return (food, grams)
        }
        if !items.isEmpty {
            store.createMeal(name: name, items: items)
        }
        savingMealSlot = nil
    }
}
