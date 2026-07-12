//
//  WaterSheets.swift
//  fitalicious
//
//  Supporting sheets for the Water screen: custom amount, goal editing,
//  and container preset management.
//

import SwiftUI

// MARK: - Custom amount

struct CustomLogSheet: View {
    @Environment(WaterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var oz = 12

    var body: some View {
        SheetScaffold(title: "Custom amount") {
            VStack(spacing: Spacing.xl) {
                OzStepper(oz: $oz, range: 1...128, step: 1)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: Spacing.s)], spacing: Spacing.s) {
                    ForEach([4, 8, 12, 16, 20, 32], id: \.self) { preset in
                        Button {
                            oz = preset
                        } label: {
                            Text("\(preset)")
                                .font(DSFont.condensed(18, relativeTo: .body))
                                .foregroundStyle(oz == preset ? Color.coal : Color.chalk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                                        .fill(oz == preset ? Color.steel : Color.chalk.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button("Log \(oz) oz") {
                    store.log(amountML: WaterStore.ml(fromOz: oz), presetName: nil)
                    dismiss()
                }
                .buttonStyle(.dsPrimary)
            }
        }
    }
}

// MARK: - Goal

struct GoalSheet: View {
    @Environment(WaterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var oz = 85

    var body: some View {
        SheetScaffold(title: "Daily goal") {
            VStack(spacing: Spacing.xl) {
                OzStepper(oz: $oz, range: 16...256, step: 4)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: Spacing.s)], spacing: Spacing.s) {
                    ForEach([64, 85, 100, 128], id: \.self) { preset in
                        Button {
                            oz = preset
                        } label: {
                            Text("\(preset)")
                                .font(DSFont.condensed(18, relativeTo: .body))
                                .foregroundStyle(oz == preset ? Color.coal : Color.chalk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                                        .fill(oz == preset ? Color.steel : Color.chalk.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button("Set goal") {
                    store.setGoal(ml: WaterStore.ml(fromOz: oz))
                    dismiss()
                }
                .buttonStyle(.dsPrimary)
            }
        }
        .onAppear { oz = store.goalOz }
    }
}

// MARK: - Containers

struct ContainersSheet: View {
    @Environment(WaterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var editing: WaterContainer?
    @State private var addingNew = false

    var body: some View {
        SheetScaffold(title: "Containers") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if store.containers.isEmpty {
                    DSCard {
                        Text("No containers yet — add the ones you actually drink from.")
                            .dsCaption()
                    }
                } else {
                    DSCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(store.containers.enumerated()), id: \.element.id) { index, container in
                                HStack(spacing: Spacing.m) {
                                    Text(container.name)
                                        .dsBody()
                                    Spacer()
                                    Text("\(WaterStore.oz(fromML: container.amountML)) oz")
                                        .font(DSFont.condensed(17, relativeTo: .body))
                                        .foregroundStyle(Color.steel)
                                    Button {
                                        editing = container
                                    } label: {
                                        Image(systemName: "pencil")
                                            .font(.subheadline)
                                            .foregroundStyle(Color.ash)
                                            .frame(width: 28, height: 28)
                                    }
                                    .accessibilityLabel("Edit \(container.name)")
                                    Button {
                                        store.deleteContainer(container)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Color.ash.opacity(0.7))
                                            .frame(width: 28, height: 28)
                                    }
                                    .accessibilityLabel("Delete \(container.name)")
                                }
                                .padding(.horizontal, Spacing.l)
                                .padding(.vertical, Spacing.m)

                                if index < store.containers.count - 1 {
                                    Divider()
                                        .overlay(Color.hairline)
                                        .padding(.leading, Spacing.l)
                                }
                            }
                        }
                    }
                }

                Button("Add container") { addingNew = true }
                    .buttonStyle(.dsGhost)
            }
        }
        .sheet(item: $editing) { container in
            ContainerFormSheet(container: container)
        }
        .sheet(isPresented: $addingNew) {
            ContainerFormSheet(container: nil)
        }
    }
}

struct ContainerFormSheet: View {
    @Environment(WaterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let container: WaterContainer?

    @State private var name = ""
    @State private var oz = 16

    var body: some View {
        SheetScaffold(title: container == nil ? "New container" : "Edit container") {
            VStack(spacing: Spacing.xl) {
                TextField("Name (e.g. Shaker)", text: $name)
                    .font(.body)
                    .foregroundStyle(Color.chalk)
                    .padding(Spacing.l)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(Color.plate)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(Color.hairline)
                    )

                OzStepper(oz: $oz, range: 1...128, step: 1)

                Button("Save") {
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    if let container {
                        store.updateContainer(container, name: trimmed, amountML: WaterStore.ml(fromOz: oz))
                    } else {
                        store.addContainer(name: trimmed, amountML: WaterStore.ml(fromOz: oz))
                    }
                    dismiss()
                }
                .buttonStyle(.dsPrimary)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear {
            if let container {
                name = container.name
                oz = WaterStore.oz(fromML: container.amountML)
            }
        }
    }
}

// MARK: - Shared pieces

/// Common sheet chrome: coal background, condensed title, done affordance.
struct SheetScaffold<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding(Spacing.l)
            }
            .background(Color.coal)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .tint(Color.ash)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.coal)
    }
}

/// Large-numeral ounce stepper: minus / value / plus.
struct OzStepper: View {
    @Binding var oz: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        HStack(spacing: Spacing.xl) {
            stepButton(systemName: "minus") {
                oz = max(range.lowerBound, oz - step)
            }
            .disabled(oz <= range.lowerBound)

            VStack(spacing: 0) {
                Text("\(oz)")
                    .font(DSFont.numeral(56, relativeTo: .largeTitle))
                    .foregroundStyle(Color.chalk)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.2), value: oz)
                Text("oz")
                    .font(DSFont.condensed(18, relativeTo: .headline))
                    .foregroundStyle(Color.ash)
            }
            .frame(minWidth: 96)

            stepButton(systemName: "plus") {
                oz = min(range.upperBound, oz + step)
            }
            .disabled(oz >= range.upperBound)
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.chalk)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.chalk.opacity(0.06)))
                .overlay(Circle().strokeBorder(Color.hairline))
        }
        .buttonStyle(.plain)
    }
}
