//
//  TargetsSheet.swift
//  fitalicious
//
//  Manual daily calorie/macro targets. Auto-calculation (the
//  is_auto_calculated flag) is a later feature.
//

import SwiftUI

struct TargetsSheet: View {
    @Environment(FoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""

    private var isValid: Bool {
        Double(kcal) != nil && Double(protein) != nil && Double(carbs) != nil && Double(fat) != nil
    }

    var body: some View {
        SheetScaffold(title: "Daily targets") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                DSLabeledField(label: "Calories", text: $kcal)

                Text("Macros (grams)")
                    .dsSectionHeader()
                HStack(alignment: .top, spacing: Spacing.s) {
                    DSLabeledField(label: "Protein", text: $protein)
                    DSLabeledField(label: "Carbs", text: $carbs)
                    DSLabeledField(label: "Fat", text: $fat)
                }

                Button("Save targets") {
                    guard let kcalValue = Double(kcal), let proteinValue = Double(protein),
                          let carbsValue = Double(carbs), let fatValue = Double(fat) else { return }
                    store.setTarget(calories: kcalValue, protein: proteinValue,
                                    carbs: carbsValue, fat: fatValue)
                    dismiss()
                }
                .buttonStyle(.dsPrimary)
                .disabled(!isValid)
            }
        }
        .onAppear {
            let target = store.targetMacros
            kcal = String(Int(target.kcal))
            protein = String(Int(target.protein))
            carbs = String(Int(target.carbs))
            fat = String(Int(target.fat))
        }
    }
}
