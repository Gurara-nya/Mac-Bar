//
//  MenuBarCategoryManagerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// Persistence, CRUD, live item resolution, and menu actions for MenuBarCategoryManager
/// using a throwaway defaults suite without putting live icons on the menu bar.
@MainActor
@Suite("Menu bar category manager", .serialized, .scratchDefaults)
struct MenuBarCategoryManagerTests {
    @Test("Starter preset persists AI, Tool, and automatic Other and reloads cleanly")
    func starterPresetRoundTrips() {
        let manager = MenuBarCategoryManager()
        manager.applyStarterPreset()

        #expect(manager.categorySet.isEnabled)
        #expect(manager.categorySet.categories.count == 2)
        #expect(manager.categorySet.showsOtherCategory)
        #expect(manager.categorySet.activeTargets.count == 3)

        let reloaded = MenuBarCategoryManager()
        #expect(reloaded.categorySet == manager.categorySet)
    }

    @Test("Malformed stored JSON falls back to an empty category set without crashing")
    func malformedDataFallsBack() {
        Defaults.store.set(Data("not-json".utf8), forKey: MenuBarCategoryManager.storageKey)
        let manager = MenuBarCategoryManager()
        #expect(manager.categorySet == .empty)
    }

    @Test("Popup style toggles smoothly between list and icon bar per target")
    func togglePopupStylePerTarget() throws {
        let manager = MenuBarCategoryManager()
        manager.applyStarterPreset()
        let aiID = try #require(manager.categorySet.categories.first?.id)

        #expect(manager.popupStyle(for: .custom(aiID)) == .list)
        #expect(manager.popupStyle(for: .other) == .list)

        manager.togglePopupStyle(for: .custom(aiID))
        #expect(manager.popupStyle(for: .custom(aiID)) == .iconBar)
        #expect(manager.popupStyle(for: .other) == .list)

        manager.togglePopupStyle(for: .custom(aiID))
        #expect(manager.popupStyle(for: .custom(aiID)) == .list)
    }

    @Test("Live resolution splits assigned items into custom categories and uncategorized hidden items into Other")
    func liveCategoryResolution() throws {
        let world = LayoutEditorWorld()
        let aiApp = LayoutEditorWorld.item(MenuBarItemTag(namespace: .string("com.openai.chat"), title: "ChatGPT"))
        let toolApp = LayoutEditorWorld.item(MenuBarItemTag(namespace: .string("com.raycast.macos"), title: "Raycast"))
        let otherApp = LayoutEditorWorld.item(MenuBarItemTag(namespace: .string("com.example.misc"), title: "Misc"))
        world.seat([aiApp, toolApp, otherApp], in: .hidden)

        let manager = MenuBarCategoryManager(createsStatusItems: false)
        manager.appState = world.appState
        let ai = manager.createCategory(name: "AI", symbol: "sparkles")
        let tool = manager.createCategory(name: "Tool", symbol: "wrench.and.screwdriver")

        var updated = manager.categorySet
        updated.assign(aiApp.uniqueIdentifier, to: ai.id)
        updated.assign(toolApp.uniqueIdentifier, to: tool.id)
        manager.commit(updated, refreshOpenPanel: false)

        #expect(manager.items(for: .custom(ai.id)).map(\.title) == ["ChatGPT"])
        #expect(manager.items(for: .custom(tool.id)).map(\.title) == ["Raycast"])
        #expect(manager.items(for: .other).map(\.title) == ["Misc"])
    }

    @Test("Category trigger labels look up through GroupFolders.label for category proxy tags")
    func proxyLabelLookup() {
        let id = UUID()
        let customName = MenuBarCategory.autosaveName(for: .custom(id))
        Defaults.store.set(
            [
                customName: "AI",
                MenuBarCategory.otherAutosaveName: "Other",
            ],
            forKey: MenuBarCategoryManager.labelsKey
        )

        #expect(GroupFolders.label(for: MenuBarItemTag(namespace: .thaw, title: customName)) == "AI")
        #expect(GroupFolders.label(for: MenuBarItemTag(namespace: .thaw, title: MenuBarCategory.otherAutosaveName)) == "Other")
        #expect(MenuBarCategoryManager.label(for: MenuBarItemTag(namespace: .string("com.example.app"), title: customName)) == nil)
    }

    @Test("Right-click menu offers Category submenu once categories are configured")
    func contextMenuOffersCategories() throws {
        let world = LayoutEditorWorld()
        let item = LayoutEditorWorld.item("ChatGPT")
        world.seat([item], in: .hidden)

        let before = try #require(
            LayoutBarItemMenu.menu(subject: .item(item), section: .hidden, orderedItems: [item], appState: world.appState)
        )
        #expect(!before.items.contains { $0.title == String(localized: "Category") })

        world.appState.categoryManager.applyStarterPreset()
        let after = try #require(
            LayoutBarItemMenu.menu(subject: .item(item), section: .hidden, orderedItems: [item], appState: world.appState)
        )
        let categoryMenu = try #require(after.items.first { $0.title == String(localized: "Category") }?.submenu)
        let titles = categoryMenu.items.filter { !$0.isSeparatorItem }.map(\.title)
        #expect(titles == [String(localized: "AI"), String(localized: "Tool"), String(localized: "Other")])
    }
}
