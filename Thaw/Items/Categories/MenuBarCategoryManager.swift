//
//  MenuBarCategoryManager.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import MenuBarModel
import Observation

/// Owns persisted menu bar categories, renders their menu bar triggers, and
/// opens their items in a smoothly morphing Thaw Bar list or icon popup.
@MainActor
@Observable
final class MenuBarCategoryManager {
    static nonisolated let storageKey = "MenuBarCategories"
    static nonisolated let labelsKey = "MenuBarCategoryLabels"

    @ObservationIgnored let diagLog = DiagLog(category: "MenuBarCategoryManager")
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let createsStatusItems: Bool
    @ObservationIgnored weak var appState: AppState?
    @ObservationIgnored var statusItems: [MenuBarCategoryTarget: NSStatusItem] = [:]

    /// Persisted category configuration. Every mutation normalizes, publishes, and persists.
    private(set) var categorySet = MenuBarCategorySet.empty

    /// Identifier of the category currently open in ThawBarPanel, used for button highlighting.
    private(set) var activeCategoryID: String?

    init(defaults: UserDefaults = Defaults.store, createsStatusItems: Bool = true) {
        self.defaults = defaults
        self.createsStatusItems = createsStatusItems
        load()
    }

    func performSetup(with appState: AppState) {
        self.appState = appState
        reconcileStatusItems()
    }

    /// Looks up a category trigger's human-readable title off the main actor for MenuBarItem.displayName.
    static nonisolated func label(for tag: MenuBarItemTag) -> String? {
        guard MenuBarCategory.isCategoryProxyTag(tag) else { return nil }
        let labels = Defaults.store.dictionary(forKey: labelsKey) as? [String: String]
        return labels?[tag.title]
    }

    // MARK: Display queries

    var hasAssignableCategories: Bool {
        categorySet.isEnabled || !categorySet.categories.isEmpty
    }

    func displayName(for target: MenuBarCategoryTarget) -> String {
        switch target {
        case let .custom(id):
            return categorySet.category(id: id)?.name ?? String(localized: "Category")
        case .other:
            let custom = categorySet.otherCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            return custom.isEmpty ? String(localized: "Other") : custom
        }
    }

    func displaySymbol(for target: MenuBarCategoryTarget) -> String {
        switch target {
        case let .custom(id):
            categorySet.category(id: id)?.symbol ?? MenuBarCategory.defaultSymbol
        case .other:
            categorySet.otherCategorySymbol
        }
    }

    func displayColorHex(for target: MenuBarCategoryTarget) -> String? {
        switch target {
        case let .custom(id):
            categorySet.category(id: id)?.colorHex
        case .other:
            categorySet.otherCategoryColorHex
        }
    }

    func displayTriggerStyle(for target: MenuBarCategoryTarget) -> MenuBarCategoryTriggerStyle {
        switch target {
        case let .custom(id):
            categorySet.category(id: id)?.triggerStyle ?? .iconAndText
        case .other:
            categorySet.otherCategoryTriggerStyle
        }
    }

    func popupStyle(for target: MenuBarCategoryTarget) -> MenuBarCategoryPopupStyle {
        categorySet.resolvedPopupStyle(for: target)
    }

    /// Resolves live items for target against the current item cache and hiding state.
    func items(for target: MenuBarCategoryTarget) -> [MenuBarItem] {
        guard let appState else { return [] }
        let switchedOff = appState.menuBarManager.nativeAppHidingExperiment.userSwitchedOffBundleIDs
        let replaced = appState.menuBarManager.systemExtraTakeover.replacedOriginalIdentifiers
        let allManaged = appState.itemManager.managedItems
        let hidden = UserSwitchedOffApps.excluding(
            appState.itemManager.managedItems(for: .hidden),
            switchedOff: switchedOff
        )
        return categorySet.resolvedItems(
            for: target,
            allManagedItems: allManaged,
            hiddenItems: hidden,
            excludedIdentifiers: replaced
        )
    }

    /// Builds the ThawBar presentation metadata for target, wired with live List / Icon Bar switching.
    func makePresentation(for target: MenuBarCategoryTarget) -> ThawBarCategoryPresentation {
        ThawBarCategoryPresentation(
            id: target.id,
            title: displayName(for: target),
            symbol: displaySymbol(for: target),
            accentColorHex: displayColorHex(for: target),
            popupStyle: popupStyle(for: target),
            onTogglePopupStyle: { [weak self] in
                self?.togglePopupStyle(for: target)
            }
        )
    }

    // MARK: Persistence

    private func load() {
        guard let data = defaults.data(forKey: Self.storageKey) else { return }
        let decoded: MenuBarCategorySet
        do {
            decoded = try JSONDecoder().decode(MenuBarCategorySet.self, from: data)
        } catch {
            diagLog.error("failed to decode persisted categories, starting empty: \(error)")
            return
        }
        guard decoded.version <= MenuBarCategorySet.currentVersion else {
            diagLog.notice("persisted categories are version \(decoded.version) > \(MenuBarCategorySet.currentVersion); ignoring")
            return
        }
        categorySet = decoded
    }

    private func persist() {
        guard categorySet != .empty else {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        do {
            try defaults.set(JSONEncoder().encode(categorySet), forKey: Self.storageKey)
        } catch {
            diagLog.error("failed to encode categories: \(error)")
        }
    }

    func commit(_ updated: MenuBarCategorySet, refreshOpenPanel: Bool = true) {
        let normalized = updated.normalized()
        guard normalized != categorySet else { return }
        categorySet = normalized
        persist()
        reconcileStatusItems()
        if refreshOpenPanel {
            syncOpenPanelPresentation()
        }
    }
}

// MARK: - Editing

extension MenuBarCategoryManager {
    func setEnabled(_ isEnabled: Bool) {
        var updated = categorySet
        updated.isEnabled = isEnabled
        commit(updated)
    }

    func setShowsOtherCategory(_ shows: Bool) {
        var updated = categorySet
        updated.showsOtherCategory = shows
        commit(updated)
    }

    func setDefaultPopupStyle(_ style: MenuBarCategoryPopupStyle) {
        var updated = categorySet
        updated.defaultPopupStyle = style
        commit(updated)
    }

    func applyStarterPreset() {
        let preset = MenuBarCategorySet.starterPreset(
            aiName: String(localized: "AI"),
            toolName: String(localized: "Tool")
        )
        commit(preset)
    }

    @discardableResult
    func createCategory(
        name: String,
        symbol: String = MenuBarCategory.defaultSymbol,
        triggerStyle: MenuBarCategoryTriggerStyle = .iconAndText
    ) -> MenuBarCategory {
        var updated = categorySet
        let created = updated.createCategory(name: name, symbol: symbol, triggerStyle: triggerStyle)
        commit(updated)
        return created
    }

    func deleteCategory(id: UUID) {
        var updated = categorySet
        updated.deleteCategory(id: id)
        commit(updated)
    }

    func rename(id: UUID, to name: String) {
        var updated = categorySet
        updated.rename(id: id, to: name)
        commit(updated)
    }

    func renameOther(to name: String) {
        var updated = categorySet
        updated.otherCategoryName = name
        commit(updated)
    }

    func updateStyle(
        id: UUID,
        symbol: String? = nil,
        colorHex: String?? = nil,
        triggerStyle: MenuBarCategoryTriggerStyle? = nil,
        popupStyle: MenuBarCategoryPopupStyle?? = nil
    ) {
        var updated = categorySet
        updated.updateStyle(
            id: id,
            symbol: symbol,
            colorHex: colorHex,
            triggerStyle: triggerStyle,
            popupStyle: popupStyle
        )
        commit(updated)
    }

    func updateOtherStyle(
        symbol: String? = nil,
        colorHex: String?? = nil,
        triggerStyle: MenuBarCategoryTriggerStyle? = nil,
        popupStyle: MenuBarCategoryPopupStyle?? = nil
    ) {
        var updated = categorySet
        if let symbol {
            updated.otherCategorySymbol = MenuBarCategory.normalizedSymbol(
                symbol,
                fallback: MenuBarCategory.defaultOtherSymbol
            )
        }
        if let colorHex {
            updated.otherCategoryColorHex = MenuBarCategory.normalizedColorHex(colorHex)
        }
        if let triggerStyle {
            updated.otherCategoryTriggerStyle = triggerStyle
        }
        if let popupStyle {
            updated.otherCategoryPopupStyle = popupStyle
        }
        commit(updated)
    }

    func moveCategory(from source: Int, to destination: Int) {
        var updated = categorySet
        updated.moveCategory(from: source, to: destination)
        commit(updated)
    }

    /// Toggles the popup view between List and Icon Bar and smoothly morphs the open panel.
    func togglePopupStyle(for target: MenuBarCategoryTarget) {
        let next: MenuBarCategoryPopupStyle = popupStyle(for: target) == .list ? .iconBar : .list
        var updated = categorySet
        updated.setPopupStyle(next, for: target)
        commit(updated)
    }

    /// Assigns items (and their app siblings on macOS 27) to a custom category, moving them to Hidden,
    /// or unassigns them so hidden items fall back to the automatic Other category.
    func assign(_ items: [MenuBarItem], to target: MenuBarCategoryTarget?) {
        guard !items.isEmpty else { return }
        let expanded: [MenuBarItem] = if let appState {
            AppSiblingSections.withAppSiblings(items, among: appState.itemManager.managedItems)
        } else {
            items
        }
        var updated = categorySet
        switch target {
        case let .custom(id):
            updated.assignMany(expanded.map(\.uniqueIdentifier), to: id)
            commit(updated)
            if let appState {
                MenuBarSearchItemActions.move(expanded, to: .hidden, appState: appState)
            }
        case .other, nil:
            updated.assignMany(expanded.map(\.uniqueIdentifier), to: nil)
            commit(updated)
        }
    }

    func removeMemberIdentifier(_ identifier: String) {
        var updated = categorySet
        updated.removeMember(identifier)
        commit(updated)
    }

    /// Updates menu bar button highlights when ThawBarPanel switches active category or closes.
    func panelDidChangeActiveCategory(id: String?) {
        activeCategoryID = id
        updateButtonHighlights()
    }
}
