//
//  MenuBarCategorySet.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

// MARK: - MenuBarCategorySet

/// Complete persisted category configuration: custom categories, their order,
/// popup display default, and the automatic Other catch-all settings.
///
/// Pure and Codable so it round-trips through defaults and can be unit-tested
/// without AppKit, AppState, or a live menu bar.
public struct MenuBarCategorySet: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var isEnabled: Bool

    /// Custom categories in left-to-right display order.
    public private(set) var categories: [MenuBarCategory]

    /// Whether an automatic "Other" trigger collects all uncategorized hidden items.
    public var showsOtherCategory: Bool

    /// Custom display name for the Other category; blank uses the localized default.
    public var otherCategoryName: String

    /// SF Symbol for the Other category trigger.
    public var otherCategorySymbol: String

    /// Optional #RRGGBB tint for the Other category trigger.
    public var otherCategoryColorHex: String?

    /// Menu bar display style for the Other category trigger.
    public var otherCategoryTriggerStyle: MenuBarCategoryTriggerStyle

    /// Per-category popup style override for Other; nil follows defaultPopupStyle.
    public var otherCategoryPopupStyle: MenuBarCategoryPopupStyle?

    /// Default popup presentation used by categories without an explicit override.
    public var defaultPopupStyle: MenuBarCategoryPopupStyle

    public static let empty = MenuBarCategorySet()

    public init(
        version: Int = MenuBarCategorySet.currentVersion,
        isEnabled: Bool = false,
        categories: [MenuBarCategory] = [],
        showsOtherCategory: Bool = true,
        otherCategoryName: String = "",
        otherCategorySymbol: String = MenuBarCategory.defaultOtherSymbol,
        otherCategoryColorHex: String? = nil,
        otherCategoryTriggerStyle: MenuBarCategoryTriggerStyle = .iconAndText,
        otherCategoryPopupStyle: MenuBarCategoryPopupStyle? = nil,
        defaultPopupStyle: MenuBarCategoryPopupStyle = .list
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.categories = categories
        self.showsOtherCategory = showsOtherCategory
        self.otherCategoryName = otherCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.otherCategorySymbol = MenuBarCategory.normalizedSymbol(
            otherCategorySymbol,
            fallback: MenuBarCategory.defaultOtherSymbol
        )
        self.otherCategoryColorHex = MenuBarCategory.normalizedColorHex(otherCategoryColorHex)
        self.otherCategoryTriggerStyle = otherCategoryTriggerStyle
        self.otherCategoryPopupStyle = otherCategoryPopupStyle
        self.defaultPopupStyle = defaultPopupStyle
        self = normalized()
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion,
            isEnabled: try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            categories: try container.decodeIfPresent([MenuBarCategory].self, forKey: .categories) ?? [],
            showsOtherCategory: try container.decodeIfPresent(Bool.self, forKey: .showsOtherCategory) ?? true,
            otherCategoryName: try container.decodeIfPresent(String.self, forKey: .otherCategoryName) ?? "",
            otherCategorySymbol: try container.decodeIfPresent(String.self, forKey: .otherCategorySymbol) ?? MenuBarCategory.defaultOtherSymbol,
            otherCategoryColorHex: try container.decodeIfPresent(String.self, forKey: .otherCategoryColorHex),
            otherCategoryTriggerStyle: try container.decodeIfPresent(MenuBarCategoryTriggerStyle.self, forKey: .otherCategoryTriggerStyle) ?? .iconAndText,
            otherCategoryPopupStyle: try container.decodeIfPresent(MenuBarCategoryPopupStyle.self, forKey: .otherCategoryPopupStyle),
            defaultPopupStyle: try container.decodeIfPresent(MenuBarCategoryPopupStyle.self, forKey: .defaultPopupStyle) ?? .list
        )
    }

    private init(uncheckedFrom source: MenuBarCategorySet, normalizedCategories: [MenuBarCategory]) {
        version = max(source.version, Self.currentVersion)
        isEnabled = source.isEnabled
        categories = normalizedCategories
        showsOtherCategory = source.showsOtherCategory
        otherCategoryName = source.otherCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        otherCategorySymbol = MenuBarCategory.normalizedSymbol(
            source.otherCategorySymbol,
            fallback: MenuBarCategory.defaultOtherSymbol
        )
        otherCategoryColorHex = MenuBarCategory.normalizedColorHex(source.otherCategoryColorHex)
        otherCategoryTriggerStyle = source.otherCategoryTriggerStyle
        otherCategoryPopupStyle = source.otherCategoryPopupStyle
        defaultPopupStyle = source.defaultPopupStyle
    }

    /// Starter preset with AI, Tool, and automatic Other enabled.
    public static func starterPreset(aiName: String = "AI", toolName: String = "Tool") -> MenuBarCategorySet {
        MenuBarCategorySet(
            isEnabled: true,
            categories: [
                MenuBarCategory(name: aiName, symbol: "sparkles", triggerStyle: .iconAndText),
                MenuBarCategory(name: toolName, symbol: "wrench.and.screwdriver", triggerStyle: .iconAndText),
            ],
            showsOtherCategory: true,
            defaultPopupStyle: .list
        )
    }

    /// Canonicalizes identifiers and guarantees each identifier belongs to at most
    /// one category (earlier category wins) while preserving empty and single-item categories.
    public func normalized() -> MenuBarCategorySet {
        var claimed = Set<String>()
        var seenIDs = Set<UUID>()
        var normalizedCategories = [MenuBarCategory]()

        for category in categories where seenIDs.insert(category.id).inserted {
            let members = MenuBarItemTag
                .canonicalPersistentIdentifiers(category.memberIdentifiers)
                .filter { claimed.insert($0).inserted }
            normalizedCategories.append(
                MenuBarCategory(
                    id: category.id,
                    name: category.name,
                    symbol: category.symbol,
                    colorHex: category.colorHex,
                    triggerStyle: category.triggerStyle,
                    popupStyle: category.popupStyle,
                    memberIdentifiers: members
                )
            )
        }

        return MenuBarCategorySet(uncheckedFrom: self, normalizedCategories: normalizedCategories)
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case isEnabled
        case categories
        case showsOtherCategory
        case otherCategoryName
        case otherCategorySymbol
        case otherCategoryColorHex
        case otherCategoryTriggerStyle
        case otherCategoryPopupStyle
        case defaultPopupStyle
    }
}

public extension MenuBarCategorySet {
    // MARK: Queries

    /// All targets currently shown in the menu bar, in left-to-right display order.
    var activeTargets: [MenuBarCategoryTarget] {
        guard isEnabled else { return [] }
        var targets = categories.map { MenuBarCategoryTarget.custom($0.id) }
        if showsOtherCategory {
            targets.append(.other)
        }
        return targets
    }

    /// All canonical identifiers currently assigned to any custom category.
    var assignedIdentifiers: Set<String> {
        Set(categories.flatMap(\.memberIdentifiers))
    }

    func category(id: UUID) -> MenuBarCategory? {
        categories.first { $0.id == id }
    }

    func category(containing identifier: String) -> MenuBarCategory? {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        return categories.first { $0.memberIdentifiers.contains(canonical) }
    }

    func resolvedPopupStyle(for target: MenuBarCategoryTarget) -> MenuBarCategoryPopupStyle {
        switch target {
        case let .custom(id):
            category(id: id)?.popupStyle ?? defaultPopupStyle
        case .other:
            otherCategoryPopupStyle ?? defaultPopupStyle
        }
    }

    /// Resolves live items for a category target.
    ///
    /// Custom categories follow their authored member order and match against
    /// all managed items (minus excluded originals). The Other category collects
    /// every categorizable item in hiddenItems not assigned to a custom category.
    func resolvedItems(
        for target: MenuBarCategoryTarget,
        allManagedItems: [MenuBarItem],
        hiddenItems: [MenuBarItem],
        excludedIdentifiers: Set<String> = []
    ) -> [MenuBarItem] {
        switch target {
        case let .custom(id):
            guard let category = category(id: id) else { return [] }
            return category.memberIdentifiers.compactMap { identifier in
                allManagedItems.first { item in
                    item.canonicalIdentifier == identifier
                        && MenuBarCategory.isCategorizable(item)
                        && !excludedIdentifiers.contains(item.canonicalIdentifier)
                }
            }
        case .other:
            let claimed = assignedIdentifiers
            return hiddenItems.filter { item in
                MenuBarCategory.isCategorizable(item)
                    && !claimed.contains(item.canonicalIdentifier)
                    && !excludedIdentifiers.contains(item.canonicalIdentifier)
            }
        }
    }

    // MARK: Mutations

    @discardableResult
    mutating func createCategory(
        name: String,
        symbol: String = MenuBarCategory.defaultSymbol,
        colorHex: String? = nil,
        triggerStyle: MenuBarCategoryTriggerStyle = .iconAndText,
        popupStyle: MenuBarCategoryPopupStyle? = nil,
        memberIdentifiers: [String] = []
    ) -> MenuBarCategory {
        let canonicalMembers = MenuBarItemTag.canonicalPersistentIdentifiers(memberIdentifiers)
        for member in canonicalMembers {
            removeFromAllCategories(member)
        }
        let category = MenuBarCategory(
            name: name,
            symbol: symbol,
            colorHex: colorHex,
            triggerStyle: triggerStyle,
            popupStyle: popupStyle,
            memberIdentifiers: canonicalMembers
        )
        categories.append(category)
        isEnabled = true
        self = normalized()
        return categories.first { $0.id == category.id } ?? category
    }

    mutating func deleteCategory(id: UUID) {
        categories.removeAll { $0.id == id }
        self = normalized()
    }

    mutating func rename(id: UUID, to name: String) {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return }
        categories[index].name = MenuBarCategory.normalizedName(name)
    }

    mutating func updateStyle(
        id: UUID,
        symbol: String? = nil,
        colorHex: String?? = nil,
        triggerStyle: MenuBarCategoryTriggerStyle? = nil,
        popupStyle: MenuBarCategoryPopupStyle?? = nil
    ) {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return }
        if let symbol {
            categories[index].symbol = MenuBarCategory.normalizedSymbol(symbol, fallback: MenuBarCategory.defaultSymbol)
        }
        if let colorHex {
            categories[index].colorHex = MenuBarCategory.normalizedColorHex(colorHex)
        }
        if let triggerStyle {
            categories[index].triggerStyle = triggerStyle
        }
        if let popupStyle {
            categories[index].popupStyle = popupStyle
        }
    }

    mutating func setPopupStyle(_ style: MenuBarCategoryPopupStyle?, for target: MenuBarCategoryTarget) {
        switch target {
        case let .custom(id):
            updateStyle(id: id, popupStyle: .some(style))
        case .other:
            otherCategoryPopupStyle = style
        }
    }

    mutating func moveCategory(from source: Int, to destination: Int) {
        guard categories.indices.contains(source) else { return }
        let moved = categories.remove(at: source)
        let target = destination.clamped(to: 0 ... categories.count)
        categories.insert(moved, at: target)
    }

    /// Assigns identifier to categoryID, or unassigns it (so it falls into Other) when nil.
    mutating func assign(_ identifier: String, to categoryID: UUID?, at index: Int? = nil) {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        guard let categoryID, let position = categories.firstIndex(where: { $0.id == categoryID }) else {
            removeFromAllCategories(canonical)
            return
        }
        removeFromAllCategories(canonical, exceptAt: position)
        categories[position].insert(canonical, at: index)
        self = normalized()
    }

    mutating func assignMany(_ identifiers: [String], to categoryID: UUID?) {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifiers(identifiers)
        for identifier in canonical {
            assign(identifier, to: categoryID)
        }
    }

    mutating func removeMember(_ identifier: String) {
        removeFromAllCategories(identifier)
        self = normalized()
    }

    private mutating func removeFromAllCategories(_ identifier: String, exceptAt keep: Int? = nil) {
        for index in categories.indices where index != keep {
            categories[index].remove(identifier)
        }
    }
}
