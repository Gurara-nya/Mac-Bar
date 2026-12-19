//
//  MenuBarCategoryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
@testable import MenuBarModel
import Testing

@Suite("Menu bar category store")
struct MenuBarCategoryTests {
    private func makeItem(
        namespace: MenuBarItemTag.Namespace = .string("com.example.app"),
        title: String,
        windowID: CGWindowID = 100
    ) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: namespace, title: title),
            windowID: windowID,
            ownerPID: 42,
            sourcePID: 42,
            bounds: CGRect(x: 0, y: 0, width: 24, height: 24),
            title: title,
            isOnScreen: true
        )
    }

    private func encoded(_ set: MenuBarCategorySet) throws -> Data {
        try JSONEncoder().encode(set)
    }

    private func decoded(_ data: Data) throws -> MenuBarCategorySet {
        try JSONDecoder().decode(MenuBarCategorySet.self, from: data)
    }

    // MARK: Codable

    @Test("Round-trips categories, styles, and Other settings through JSON")
    func codableRoundTrip() throws {
        var set = MenuBarCategorySet.starterPreset()
        let aiID = try #require(set.categories.first?.id)
        set.assign("com.openai.chat:ChatGPT", to: aiID)
        set.updateStyle(id: aiID, colorHex: "#3366ff", triggerStyle: .textOnly, popupStyle: .some(.iconBar))
        set.otherCategoryName = "Misc"
        set.otherCategoryTriggerStyle = .iconOnly
        set.defaultPopupStyle = .list

        let restored = try decoded(encoded(set))

        #expect(restored == set)
        #expect(restored.categories.first?.colorHex == "#3366FF")
        #expect(restored.categories.first?.triggerStyle == .textOnly)
        #expect(restored.categories.first?.popupStyle == .iconBar)
        #expect(restored.otherCategoryName == "Misc")
    }

    @Test("Unknown fields and missing version decode cleanly with defaults")
    func resilientDecode() throws {
        let json = Data(#"{"isEnabled":true,"futureField":123}"#.utf8)
        let set = try decoded(json)

        #expect(set.version == MenuBarCategorySet.currentVersion)
        #expect(set.isEnabled)
        #expect(set.showsOtherCategory)
        #expect(set.defaultPopupStyle == .list)
    }

    // MARK: Empty and single-item categories

    @Test("Empty and single-item categories are preserved by normalization")
    func preservesSmallCategories() {
        var set = MenuBarCategorySet()
        let emptyCategory = set.createCategory(name: "AI", symbol: "sparkles")
        let singleCategory = set.createCategory(name: "Tool", symbol: "hammer", memberIdentifiers: ["com.tool.app:Tool"])

        #expect(set.isEnabled)
        #expect(set.categories.count == 2)
        #expect(set.category(id: emptyCategory.id)?.memberIdentifiers.isEmpty == true)
        #expect(set.category(id: singleCategory.id)?.memberIdentifiers == ["com.tool.app:Tool"])
    }

    @Test("Contested identifiers keep the earlier category on normalization, while assign steals")
    func deduplicationAndStealing() {
        let first = MenuBarCategory(name: "AI", memberIdentifiers: ["com.a:One"])
        let second = MenuBarCategory(name: "Tool", memberIdentifiers: ["com.a:One", "com.b:Two"])
        var set = MenuBarCategorySet(isEnabled: true, categories: [first, second])

        #expect(set.category(id: first.id)?.memberIdentifiers == ["com.a:One"])
        #expect(set.category(id: second.id)?.memberIdentifiers == ["com.b:Two"])

        set.assign("com.a:One", to: second.id)
        #expect(set.category(id: first.id)?.memberIdentifiers.isEmpty == true)
        #expect(set.category(id: second.id)?.memberIdentifiers == ["com.b:Two", "com.a:One"])

        set.assign("com.a:One", to: nil)
        #expect(set.category(containing: "com.a:One") == nil)
    }

    // MARK: Reordering and styles

    @Test("Reordering categories preserves identities and updates activeTargets order")
    func reorderCategories() {
        var set = MenuBarCategorySet.starterPreset()
        let firstID = set.categories[0].id
        let secondID = set.categories[1].id

        set.moveCategory(from: 0, to: 1)

        #expect(set.categories.map(\.id) == [secondID, firstID])
        #expect(set.activeTargets == [.custom(secondID), .custom(firstID), .other])
    }

    @Test("Per-category popup style overrides defaultPopupStyle")
    func popupStyleResolution() {
        var set = MenuBarCategorySet.starterPreset()
        let aiID = set.categories[0].id
        let toolID = set.categories[1].id

        #expect(set.resolvedPopupStyle(for: .custom(aiID)) == .list)
        #expect(set.resolvedPopupStyle(for: .other) == .list)

        set.setPopupStyle(.iconBar, for: .custom(aiID))
        set.defaultPopupStyle = .iconBar
        set.setPopupStyle(.list, for: .other)

        #expect(set.resolvedPopupStyle(for: .custom(aiID)) == .iconBar)
        #expect(set.resolvedPopupStyle(for: .custom(toolID)) == .iconBar)
        #expect(set.resolvedPopupStyle(for: .other) == .list)
    }

    // MARK: Live item resolution & automatic Other

    @Test("Other collects uncategorized hidden items while excluding assigned, control, and Thaw items")
    func otherCategoryCatchAll() {
        let chatGPT = makeItem(namespace: .string("com.openai.chat"), title: "ChatGPT", windowID: 1)
        let raycast = makeItem(namespace: .string("com.raycast.macos"), title: "Raycast", windowID: 2)
        let slack = makeItem(namespace: .string("com.tinyspeck.slackmacgap"), title: "Slack", windowID: 3)
        let proxy = makeItem(namespace: .thaw, title: MenuBarCategory.otherAutosaveName, windowID: 4)
        let control = makeItem(namespace: .thaw, title: "Thaw.ControlItem.Hidden", windowID: 5)

        var set = MenuBarCategorySet.starterPreset()
        let aiID = set.categories[0].id
        let toolID = set.categories[1].id
        set.assign(chatGPT.uniqueIdentifier, to: aiID)
        set.assign(raycast.uniqueIdentifier, to: toolID)

        let allItems = [chatGPT, raycast, slack, proxy, control]
        let aiItems = set.resolvedItems(for: .custom(aiID), allManagedItems: allItems, hiddenItems: allItems)
        let toolItems = set.resolvedItems(for: .custom(toolID), allManagedItems: allItems, hiddenItems: allItems)
        let otherItems = set.resolvedItems(for: .other, allManagedItems: allItems, hiddenItems: allItems)

        #expect(aiItems.map(\.title) == ["ChatGPT"])
        #expect(toolItems.map(\.title) == ["Raycast"])
        #expect(otherItems.map(\.title) == ["Slack"])
    }

    @Test("Proxy tag detection matches category autosave names only")
    func proxyTagDetection() {
        let id = UUID()
        let customTag = MenuBarItemTag(namespace: .thaw, title: MenuBarCategory.autosaveName(for: .custom(id)))
        let otherTag = MenuBarItemTag(namespace: .thaw, title: MenuBarCategory.otherAutosaveName)
        let folderTag = MenuBarItemTag(namespace: .thaw, title: "Thaw.Proxy.Folder.\(id.uuidString)")
        let foreignTag = MenuBarItemTag(namespace: .string("com.other.app"), title: MenuBarCategory.otherAutosaveName)

        #expect(MenuBarCategory.isCategoryProxyTag(customTag))
        #expect(MenuBarCategory.isCategoryProxyTag(otherTag))
        #expect(!MenuBarCategory.isCategoryProxyTag(folderTag))
        #expect(!MenuBarCategory.isCategoryProxyTag(foreignTag))
    }
}
