//
//  AddFoodSheet.swift
//  fitalicious
//
//  The add flow for a meal slot: search (my foods + USDA + Open Food Facts,
//  with barcode scan), quick-add macros, and saved meals.
//

import SwiftUI

struct AddFoodSheet: View {
    enum Tab: String, CaseIterable {
        case search = "Search"
        case quick = "Quick add"
        case meals = "Meals"
    }

    let slot: MealSlot

    @Environment(FoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var tab: Tab = .search
    @State private var query = ""
    @State private var usdaResults: [FoodSearchResult] = []
    @State private var offResults: [FoodSearchResult] = []
    @State private var isSearching = false
    @State private var searched = false
    @State private var selection: FoodSelection?
    @State private var showScanner = false
    @State private var showCustomForm = false
    @State private var scanMessage: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        SheetScaffold(title: "Add to \(slot.title)") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Picker("Mode", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)

                switch tab {
                case .search: searchTab
                case .quick: QuickAddForm(slot: slot) { dismiss() }
                case .meals: mealsTab
                }
            }
        }
        .sheet(item: $selection) { selection in
            FoodDetailSheet(selection: selection, slot: slot) { dismiss() }
        }
        .sheet(isPresented: $showScanner) {
            BarcodeScanSheet { code in
                showScanner = false
                Task { await handleScan(code: code) }
            }
        }
        .sheet(isPresented: $showCustomForm) {
            CustomFoodSheet(slot: slot) { dismiss() }
        }
    }

    // MARK: - Search

    private var searchTab: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            HStack(spacing: Spacing.s) {
                TextField("Search foods", text: $query)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await runSearch() } }
                    .overlay(alignment: .trailing) {
                        if isSearching {
                            ProgressView()
                                .tint(Color.ash)
                                .padding(.trailing, Spacing.s)
                        }
                    }
                    .dsField()
                    .onChange(of: query) { _, newValue in
                        scheduleTypeahead(for: newValue)
                    }
                Button {
                    showScanner = true
                } label: {
                    Image(systemName: "barcode.viewfinder")
                        .font(.title3)
                        .foregroundStyle(Color.chalk)
                        .frame(width: 52, height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(Color.plate)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(Color.hairline)
                        )
                }
                .accessibilityLabel("Scan barcode")
            }

            if let scanMessage {
                Text(scanMessage)
                    .font(.footnote)
                    .foregroundStyle(Color.brass)
            }

            Group {
                let mine = myFoodMatches
                if !mine.isEmpty {
                    resultSection("My foods") {
                        ForEach(mine, id: \.id) { food in
                            resultRow(name: food.name, brand: food.brand, kcal: food.caloriesPer100g) {
                                selection = FoodSelection(cached: food)
                            }
                        }
                    }
                }
                if !usdaResults.isEmpty {
                    resultSection("USDA") {
                        ForEach(usdaResults) { result in
                            resultRow(name: result.name, brand: result.brand, kcal: result.caloriesPer100g) {
                                selection = FoodSelection(result: result)
                            }
                        }
                    }
                }
                if !offResults.isEmpty {
                    resultSection("Open Food Facts") {
                        ForEach(offResults) { result in
                            resultRow(name: result.name, brand: result.brand, kcal: result.caloriesPer100g) {
                                selection = FoodSelection(result: result)
                            }
                        }
                    }
                }
                if searched && !isSearching && mine.isEmpty && usdaResults.isEmpty && offResults.isEmpty {
                    Text("No results. Try another term, or create it as a custom food.")
                        .dsCaption()
                        .padding(.vertical, Spacing.l)
                }
            }

            Button("Create custom food") { showCustomForm = true }
                .buttonStyle(.dsGhost)
        }
    }

    private var myFoodMatches: [FoodItem] {
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return store.cachedFoods.filter { $0.source == .custom } }
        return store.cachedFoods.filter { $0.name.lowercased().contains(trimmed) }
    }

    /// Debounced type-ahead: waits for a typing pause so we don't hammer the
    /// rate-limited search APIs on every keystroke.
    private func scheduleTypeahead(for text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3 else {
            usdaResults = []
            offResults = []
            searched = false
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await runSearch()
        }
    }

    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        scanMessage = nil
        let results = await FoodSearchAPI.search(query: trimmed)
        guard !Task.isCancelled else { return }
        usdaResults = results.usda
        offResults = results.openFoodFacts
        isSearching = false
        searched = true
    }

    private func handleScan(code: String) async {
        // Local cache first (previously scanned/logged products)
        if let cached = store.cachedFoods.first(where: { $0.barcode == code }) {
            selection = FoodSelection(cached: cached)
            return
        }
        isSearching = true
        scanMessage = nil
        let result = try? await FoodSearchAPI.lookupBarcode(code)
        isSearching = false
        if let result {
            selection = FoodSelection(result: result)
        } else {
            scanMessage = "Barcode \(code) not found in Open Food Facts — create it as a custom food."
        }
    }

    private func resultSection(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title)
                .dsSectionHeader()
            DSCard(padding: 0) {
                VStack(spacing: 0) { rows() }
            }
        }
    }

    private func resultRow(name: String, brand: String?, kcal: Double, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .dsBody()
                        .lineLimit(1)
                    if let brand, !brand.isEmpty {
                        Text(brand)
                            .font(.caption)
                            .foregroundStyle(Color.ash)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text("\(Int(kcal)) Cal/100g")
                    .font(.caption)
                    .foregroundStyle(Color.ash)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Meals

    private var mealsTab: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            if store.meals.isEmpty {
                DSCard {
                    Text("No saved meals yet. Log foods into a slot, then use the ⋯ menu on that slot to save it as a reusable meal.")
                        .dsCaption()
                }
            } else {
                DSCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(store.meals.enumerated()), id: \.element.id) { index, meal in
                            let macros = store.mealMacros(mealID: meal.id)
                            HStack(spacing: Spacing.m) {
                                Button {
                                    store.log(meal: meal, slot: slot)
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(meal.name)
                                                .dsBody()
                                            Text("P \(Int(macros.protein)) · C \(Int(macros.carbs)) · F \(Int(macros.fat))")
                                                .font(.caption)
                                                .foregroundStyle(Color.ash)
                                        }
                                        Spacer()
                                        Text("\(Int(macros.kcal))")
                                            .font(DSFont.condensed(17, relativeTo: .body))
                                            .foregroundStyle(Color.brass)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    store.deleteMeal(meal)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.ash.opacity(0.7))
                                        .frame(width: 28, height: 28)
                                }
                                .accessibilityLabel("Delete \(meal.name)")
                            }
                            .padding(.horizontal, Spacing.l)
                            .padding(.vertical, Spacing.m)

                            if index < store.meals.count - 1 {
                                Divider()
                                    .overlay(Color.hairline)
                                    .padding(.leading, Spacing.l)
                            }
                        }
                    }
                }
                Text("Tap a meal to log the whole thing to \(slot.title).")
                    .dsCaption()
            }
        }
    }
}

// MARK: - Selection wrapper

struct FoodSelection: Identifiable {
    enum Kind {
        case result(FoodSearchResult)
        case cached(FoodItem)
    }

    let kind: Kind

    var id: String {
        switch kind {
        case .result(let result): result.id
        case .cached(let food): food.id.uuidString
        }
    }

    var name: String {
        switch kind {
        case .result(let result): result.name
        case .cached(let food): food.name
        }
    }

    var brand: String? {
        switch kind {
        case .result(let result): result.brand
        case .cached(let food): food.brand
        }
    }

    var per100: MacroTotals {
        switch kind {
        case .result(let result):
            MacroTotals(kcal: result.caloriesPer100g, protein: result.proteinPer100g,
                        carbs: result.carbsPer100g, fat: result.fatPer100g)
        case .cached(let food):
            MacroTotals(kcal: food.caloriesPer100g, protein: food.proteinPer100g,
                        carbs: food.carbsPer100g, fat: food.fatPer100g)
        }
    }

    init(result: FoodSearchResult) { kind = .result(result) }
    init(cached: FoodItem) { kind = .cached(cached) }
}

// MARK: - Portion + log

struct FoodDetailSheet: View {
    let selection: FoodSelection
    let slot: MealSlot
    let onLogged: () -> Void

    @Environment(FoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var grams: Double = 100

    private var macros: MacroTotals { selection.per100 * (grams / 100) }

    var body: some View {
        SheetScaffold(title: selection.name) {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if let brand = selection.brand, !brand.isEmpty {
                    Text(brand)
                        .dsCaption()
                }

                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text("\(Int(macros.kcal))")
                        .font(DSFont.numeral(56, relativeTo: .largeTitle))
                        .foregroundStyle(Color.brass)
                        .contentTransition(.numericText())
                        .animation(.snappy(duration: 0.2), value: grams)
                    Text("Cal")
                        .font(DSFont.condensed(20, relativeTo: .title3))
                        .foregroundStyle(Color.ash)
                }

                Text("P \(Int(macros.protein))g · C \(Int(macros.carbs))g · F \(Int(macros.fat))g")
                    .font(DSFont.condensed(17, relativeTo: .body))
                    .foregroundStyle(Color.chalk)

                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Amount")
                        .dsSectionHeader()
                    HStack(spacing: Spacing.s) {
                        ForEach([50, 100, 150, 200, 250], id: \.self) { preset in
                            Button {
                                grams = Double(preset)
                            } label: {
                                Text("\(preset)g")
                                    .font(DSFont.condensed(16, relativeTo: .subheadline))
                                    .foregroundStyle(Int(grams) == preset ? Color.coal : Color.chalk)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                                            .fill(Int(grams) == preset ? Color.brass : Color.chalk.opacity(0.06))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Slider(value: $grams, in: 5...500, step: 5)
                        .tint(.brass)
                    Text("\(Int(grams)) grams")
                        .dsCaption()
                }

                Button("Log to \(slot.title)") {
                    switch selection.kind {
                    case .result(let result):
                        store.log(result: result, grams: grams, slot: slot)
                    case .cached(let food):
                        store.log(food: food, grams: grams, slot: slot)
                    }
                    dismiss()
                    onLogged()
                }
                .buttonStyle(.dsPrimary)
            }
        }
    }
}

// MARK: - Quick add

struct QuickAddForm: View {
    let slot: MealSlot
    let onLogged: () -> Void

    @Environment(FoodStore.self) private var store

    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            DSLabeledField(label: "Calories (required)", text: $kcal)
            HStack(alignment: .top, spacing: Spacing.s) {
                DSLabeledField(label: "Protein g", text: $protein)
                DSLabeledField(label: "Carbs g", text: $carbs)
                DSLabeledField(label: "Fat g", text: $fat)
            }
            Button("Log to \(slot.title)") {
                guard let kcalValue = Double(kcal), kcalValue > 0 else { return }
                store.quickAdd(
                    kcal: kcalValue,
                    protein: Double(protein),
                    carbs: Double(carbs),
                    fat: Double(fat),
                    slot: slot
                )
                onLogged()
            }
            .buttonStyle(.dsPrimary)
            .disabled(Double(kcal) == nil)
        }
    }
}

// MARK: - Custom food

struct CustomFoodSheet: View {
    let slot: MealSlot
    let onLogged: () -> Void

    @Environment(FoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var brand = ""
    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var barcode = ""
    @State private var logAfterSaving = true

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && Double(kcal) != nil
    }

    var body: some View {
        SheetScaffold(title: "Custom food") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                TextField("Name", text: $name)
                    .dsField()
                TextField("Brand (optional)", text: $brand)
                    .dsField()

                Text("Per 100 grams")
                    .dsSectionHeader()
                DSLabeledField(label: "Calories", text: $kcal, keyboard: .decimalPad)
                HStack(alignment: .top, spacing: Spacing.s) {
                    DSLabeledField(label: "Protein g", text: $protein, keyboard: .decimalPad)
                    DSLabeledField(label: "Carbs g", text: $carbs, keyboard: .decimalPad)
                    DSLabeledField(label: "Fat g", text: $fat, keyboard: .decimalPad)
                }
                TextField("Barcode (optional)", text: $barcode)
                    .keyboardType(.numberPad)
                    .dsField()

                Toggle("Log 100g to \(slot.title) now", isOn: $logAfterSaving)
                    .foregroundStyle(Color.chalk)
                    .tint(.ember)

                Button("Save") {
                    let food = store.createCustomFood(
                        name: name.trimmingCharacters(in: .whitespaces),
                        brand: brand.isEmpty ? nil : brand,
                        kcal: Double(kcal) ?? 0,
                        protein: Double(protein) ?? 0,
                        carbs: Double(carbs) ?? 0,
                        fat: Double(fat) ?? 0,
                        barcode: barcode.isEmpty ? nil : barcode
                    )
                    if logAfterSaving {
                        store.log(food: food, grams: 100, slot: slot)
                    }
                    dismiss()
                    onLogged()
                }
                .buttonStyle(.dsPrimary)
                .disabled(!isValid)
            }
        }
    }
}
