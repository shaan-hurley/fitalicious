//
//  WaterView.swift
//  fitalicious
//
//  The first fully-built domain: tap-to-log with container presets, custom
//  amounts, editable goal, and the Loaded Bar as the hero progress element.
//

import SwiftUI

struct WaterView: View {
    @Environment(WaterStore.self) private var store

    @State private var showContainers = false
    @State private var showGoal = false
    @State private var showCustom = false

    private var goalReached: Bool { store.progress >= 1 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    ScreenHeader(title: "Water")
                    heroCard
                    logSection
                    todaySection
                }
                .padding(Spacing.l)
            }
            .background(Color.coal)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .refreshable { await store.sync() }
            .sensoryFeedback(.success, trigger: goalReached) { !$0 && $1 }
            .sensoryFeedback(.impact(weight: .medium), trigger: store.todayTotalML)
            .sheet(isPresented: $showContainers) { ContainersSheet() }
            .sheet(isPresented: $showGoal) { GoalSheet() }
            .sheet(isPresented: $showCustom) { CustomLogSheet() }
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        DSCard(padding: Spacing.xl) {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack(alignment: .top) {
                    StatBlock(
                        label: "Today",
                        value: "\(store.todayOz)",
                        unit: "of \(store.goalOz) oz",
                        tint: .steel,
                        size: .hero
                    )
                    Spacer()
                    Button {
                        showGoal = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Color.ash)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.chalk.opacity(0.06)))
                    }
                    .accessibilityLabel("Edit daily goal")
                }

                LoadedBar(progress: store.progress, tint: .steel)

                Text(statusLine)
                    .font(.footnote)
                    .foregroundStyle(goalReached ? Color.brass : Color.ash)
            }
        }
    }

    private var statusLine: String {
        if goalReached {
            return store.surplusOz > 0 ? "Bar loaded. +\(store.surplusOz) oz over." : "Bar loaded."
        }
        return "\(store.remainingOz) oz to go."
    }

    // MARK: - Log

    private var logSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Text("Log")
                    .dsSectionHeader()
                Spacer()
                Button("Containers") { showContainers = true }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.steel)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: Spacing.s)], spacing: Spacing.s) {
                ForEach(store.containers, id: \.id) { container in
                    Button {
                        store.log(amountML: container.amountML, presetName: container.name)
                    } label: {
                        ContainerChip(
                            name: container.name,
                            oz: WaterStore.oz(fromML: container.amountML)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    showCustom = true
                } label: {
                    VStack(spacing: Spacing.xs) {
                        Image(systemName: "plus")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(Color.ash)
                        Text("Custom")
                            .font(.footnote)
                            .foregroundStyle(Color.ash)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 74)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(Color.chalk.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Today's entries

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Today's entries")
                .dsSectionHeader()

            if store.todayLogs.isEmpty {
                DSCard {
                    Text("Nothing on the bar yet. First plate's the hardest.")
                        .dsCaption()
                }
            } else {
                DSCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(store.todayLogs.enumerated()), id: \.element.id) { index, log in
                            HStack(spacing: Spacing.m) {
                                Text(log.loggedAt.formatted(date: .omitted, time: .shortened))
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(Color.ash)
                                    .frame(width: 72, alignment: .leading)
                                Text(log.containerPreset ?? "Custom")
                                    .dsBody()
                                Spacer()
                                Text("\(WaterStore.oz(fromML: log.amountML)) oz")
                                    .font(DSFont.condensed(17, relativeTo: .body))
                                    .foregroundStyle(Color.steel)
                                Button {
                                    store.deleteLog(log)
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

                            if index < store.todayLogs.count - 1 {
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
}

/// Tappable container preset chip.
private struct ContainerChip: View {
    let name: String
    let oz: Int

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text("\(oz)")
                .font(DSFont.numeral(26, relativeTo: .title2))
                .foregroundStyle(Color.steel)
            Text("\(name) · oz")
                .font(.footnote)
                .foregroundStyle(Color.ash)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 74)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(Color.plate)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Color.hairline)
        )
    }
}
