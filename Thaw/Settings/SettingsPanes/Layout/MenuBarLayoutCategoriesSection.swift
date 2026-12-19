//
//  MenuBarLayoutCategoriesSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Manages menu bar categories (for example AI, Tool, Other) from Layout Settings:
/// create, rename, reorder, customize menu bar label/icon and popup list style, and assign apps.
struct MenuBarLayoutCategoriesSection: View {
    @Environment(AppState.self) private var appState
    @State private var newCategoryName = ""
    @State private var otherNameDraft = ""
    @State private var liveItemsByID = [String: MenuBarItem]()
    @State private var assignableItems = [MenuBarItem]()

    private var manager: MenuBarCategoryManager {
        appState.categoryManager
    }

    private var categorySet: MenuBarCategorySet {
        manager.categorySet
    }

    var body: some View {
        overviewSection
            .settingsSearchAnchor("layout.categories")
        if !categorySet.categories.isEmpty {
            customCategoriesSection
        }
        otherCategorySection
            .onChange(of: appState.itemManager.managedItemTags, initial: true) {
                rebuildLiveItems()
            }
            .onAppear {
                otherNameDraft = categorySet.otherCategoryName
            }
            .onChange(of: categorySet.otherCategoryName) { _, updated in
                if otherNameDraft != updated {
                    otherNameDraft = updated
                }
            }
    }

    private var overviewSection: some View {
        ThawSection("Menu bar categories") {
            Toggle(
                "Show categories in the menu bar",
                isOn: Binding(
                    get: { categorySet.isEnabled },
                    set: { manager.setEnabled($0) }
                )
            )
            .help("Places each category in the menu bar and opens its items in a smooth, continuous popup.")

            ThawPicker(
                "Default popup view",
                selection: Binding(
                    get: { categorySet.defaultPopupStyle },
                    set: { manager.setDefaultPopupStyle($0) }
                )
            ) {
                ForEach(MenuBarCategoryPopupStyle.allCases) { style in
                    Text(style.localizedLabel).tag(style)
                }
            }

            HStack(spacing: ThawSpacing.base) {
                TextField("New category name (e.g. AI, Tool)", text: $newCategoryName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addNewCategory() }
                Button("Add Category") {
                    addNewCategory()
                }
                .buttonStyle(.settingsGlass)
                .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if categorySet.categories.isEmpty {
                HStack(spacing: ThawSpacing.base) {
                    Text("Start with AI, Tool, and an automatic Other category for uncategorized hidden items.")
                        .font(ThawType.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: ThawSpacing.base)
                    Button("Add Starter Preset") {
                        manager.applyStarterPreset()
                    }
                    .buttonStyle(.settingsGlass)
                }
            }
        }
        .thawAnimation(ThawMotion.settle, value: categorySet.isEnabled)
        .thawAnimation(ThawMotion.settle, value: categorySet.categories.isEmpty)
    }

    private var customCategoriesSection: some View {
        let categories = categorySet.categories
        return ThawSection("Custom categories") {
            ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                MenuBarCategoryRowView(
                    category: category,
                    index: index,
                    totalCount: categories.count,
                    liveItemsByID: liveItemsByID,
                    assignableItems: assignableItems
                )
                if index + 1 < categories.count {
                    Divider()
                }
            }
            Text("Assigning an app moves it into Hidden so it opens cleanly under its category. Clicking between categories glides the popup continuously.")
                .font(ThawType.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .thawAnimation(ThawMotion.settle, value: categories.map(\.id))
        .thawAnimation(ThawMotion.settle, value: categories.map(\.memberIdentifiers))
    }

    private var otherCategorySection: some View {
        let otherCount = manager.items(for: .other).count
        return ThawSection("Other (uncategorized items)") {
            Toggle(
                "Show automatic Other category",
                isOn: Binding(
                    get: { categorySet.showsOtherCategory },
                    set: { manager.setShowsOtherCategory($0) }
                )
            )
            .help("Collects every hidden menu bar item not assigned to a custom category.")

            if categorySet.showsOtherCategory {
                HStack(spacing: ThawSpacing.base) {
                    Text("Label")
                        .font(ThawType.detail)
                        .foregroundStyle(.secondary)
                    TextField("Other", text: $otherNameDraft)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { manager.renameOther(to: otherNameDraft) }
                }
                MenuBarCategoryStyleControls(
                    triggerStyle: Binding(
                        get: { categorySet.otherCategoryTriggerStyle },
                        set: { manager.updateOtherStyle(triggerStyle: $0) }
                    ),
                    symbol: Binding(
                        get: { categorySet.otherCategorySymbol },
                        set: { manager.updateOtherStyle(symbol: $0) }
                    ),
                    colorHex: Binding(
                        get: { categorySet.otherCategoryColorHex },
                        set: { manager.updateOtherStyle(colorHex: .some($0)) }
                    ),
                    popupStyle: Binding(
                        get: { categorySet.otherCategoryPopupStyle },
                        set: { manager.updateOtherStyle(popupStyle: .some($0)) }
                    )
                )
                Text("Currently collects \(otherCount) uncategorized hidden item(s).")
                    .font(ThawType.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .thawAnimation(ThawMotion.settle, value: categorySet.showsOtherCategory)
    }

    private func addNewCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let symbol = Self.suggestedSymbol(for: trimmed)
        manager.createCategory(name: trimmed, symbol: symbol, triggerStyle: .iconAndText)
        newCategoryName = ""
    }

    private static func suggestedSymbol(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("ai") || lower.contains("gpt") || lower.contains("llm") {
            return "sparkles"
        }
        if lower.contains("tool") || lower.contains("dev") || lower.contains("util") {
            return "wrench.and.screwdriver"
        }
        return MenuBarCategory.defaultSymbol
    }

    private func rebuildLiveItems() {
        let items = MenuBarSection.Name.allCases.flatMap {
            appState.itemManager.managedItems(for: $0)
        }
        liveItemsByID = Dictionary(items.map { ($0.uniqueIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        assignableItems = items
            .filter { MenuBarCategory.isCategorizable($0) }
            .sorted {
                MenuBarItemDisplayName.displayName(for: $0)
                    .localizedCaseInsensitiveCompare(MenuBarItemDisplayName.displayName(for: $1)) == .orderedAscending
            }
    }
}
