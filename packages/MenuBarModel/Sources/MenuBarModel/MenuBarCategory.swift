//
//  MenuBarCategory.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

// MARK: - MenuBarCategoryTriggerStyle

/// How a category trigger appears in the macOS menu bar.
public enum MenuBarCategoryTriggerStyle: String, Codable, Equatable, CaseIterable, Sendable, Identifiable {
    case iconAndText
    case textOnly
    case iconOnly

    public var id: String {
        rawValue
    }
}

// MARK: - MenuBarCategoryPopupStyle

/// How a category's popup presents its menu bar items.
public enum MenuBarCategoryPopupStyle: String, Codable, Equatable, CaseIterable, Sendable, Identifiable {
    /// A vertical list showing each item's icon and name.
    case list
    /// The classic icon-only Thaw Bar layout.
    case iconBar

    public var id: String {
        rawValue
    }
}

// MARK: - MenuBarCategoryTarget

/// Identifies either a user-created category or the automatic Other catch-all.
public enum MenuBarCategoryTarget: Hashable, Codable, Sendable, Identifiable {
    case custom(UUID)
    case other

    public var id: String {
        switch self {
        case let .custom(uuid):
            uuid.uuidString
        case .other:
            "other"
        }
    }
}

// MARK: - MenuBarCategory

/// A user-authored menu bar category that owns a menu bar trigger button
/// and opens its assigned items in a floating list or icon bar.
///
/// Unlike MenuBarItemGroup, a category can be empty or hold a single item,
/// never dissolves automatically when apps quit, and keeps its own trigger
/// and popup display preferences.
public struct MenuBarCategory: Codable, Equatable, Sendable, Identifiable {
    /// Prefix nested under GroupFolders.autosavePrefix ("Thaw.Proxy.Folder.")
    /// so new-item relocation and search automatically treat category triggers
    /// as Thaw proxy items without colliding with UUID-named group folders.
    public static let autosavePrefix = "Thaw.Proxy.Folder.Category."
    public static let otherAutosaveName = autosavePrefix + "Other"

    public static let defaultSymbol = "folder"
    public static let defaultOtherSymbol = "ellipsis.circle"

    /// Curated SF Symbols suited for menu bar category triggers.
    public static let symbols: [String] = [
        "sparkles",
        "brain",
        "cpu",
        "wrench.and.screwdriver",
        "hammer",
        "terminal",
        "ellipsis.circle",
        "square.grid.2x2",
        "folder",
        "folder.fill",
        "tray.full",
        "archivebox",
        "briefcase",
        "star",
        "bolt",
        "cloud",
        "globe",
        "message",
        "bell",
        "gearshape",
        "paintbrush",
        "music.note",
        "camera",
        "lock",
        "tag",
        "bookmark",
    ]

    public let id: UUID

    /// Display name shown on the menu bar button and popup header.
    public var name: String

    /// SF Symbol name shown when triggerStyle includes an icon.
    public var symbol: String

    /// Optional #RRGGBB sRGB tint; nil renders in the menu bar's template ink.
    public var colorHex: String?

    /// Whether the menu bar button shows icon + text, text only, or icon only.
    public var triggerStyle: MenuBarCategoryTriggerStyle

    /// Per-category popup style override; nil follows the category set's default.
    public var popupStyle: MenuBarCategoryPopupStyle?

    /// Canonical persistent item identifiers in authored order.
    public private(set) var memberIdentifiers: [String]

    public init(
        id: UUID = UUID(),
        name: String,
        symbol: String = MenuBarCategory.defaultSymbol,
        colorHex: String? = nil,
        triggerStyle: MenuBarCategoryTriggerStyle = .iconAndText,
        popupStyle: MenuBarCategoryPopupStyle? = nil,
        memberIdentifiers: [String] = []
    ) {
        self.id = id
        self.name = Self.normalizedName(name)
        self.symbol = Self.normalizedSymbol(symbol, fallback: Self.defaultSymbol)
        self.colorHex = Self.normalizedColorHex(colorHex)
        self.triggerStyle = triggerStyle
        self.popupStyle = popupStyle
        self.memberIdentifiers = MenuBarItemTag.canonicalPersistentIdentifiers(memberIdentifiers)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        let rawName = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        name = Self.normalizedName(rawName)
        let rawSymbol = try container.decodeIfPresent(String.self, forKey: .symbol) ?? Self.defaultSymbol
        symbol = Self.normalizedSymbol(rawSymbol, fallback: Self.defaultSymbol)
        colorHex = Self.normalizedColorHex(try container.decodeIfPresent(String.self, forKey: .colorHex))
        triggerStyle = try container.decodeIfPresent(MenuBarCategoryTriggerStyle.self, forKey: .triggerStyle) ?? .iconAndText
        popupStyle = try container.decodeIfPresent(MenuBarCategoryPopupStyle.self, forKey: .popupStyle)
        let rawMembers = try container.decodeIfPresent([String].self, forKey: .memberIdentifiers) ?? []
        memberIdentifiers = MenuBarItemTag.canonicalPersistentIdentifiers(rawMembers)
    }

    public static func autosaveName(for target: MenuBarCategoryTarget) -> String {
        switch target {
        case let .custom(id):
            autosavePrefix + id.uuidString
        case .other:
            otherAutosaveName
        }
    }

    public static func isCategoryProxyTag(_ tag: MenuBarItemTag) -> Bool {
        tag.isThawOwnedNamespace && tag.title.hasPrefix(autosavePrefix)
    }

    /// Trims whitespace and guarantees a non-empty name.
    public static func normalizedName(_ name: String, fallback: String = "Category") -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    /// Trims whitespace and guarantees a non-empty symbol name.
    public static func normalizedSymbol(_ symbol: String, fallback: String) -> String {
        let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    /// Normalizes a #RRGGBB hex string, discarding malformed input.
    public static func normalizedColorHex(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let hex = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard hex.count == 6, Int(hex, radix: 16) != nil else { return nil }
        return "#\(hex.uppercased())"
    }

    /// Inserts identifier at index (appending when nil), removing any existing occurrence first.
    public mutating func insert(_ identifier: String, at index: Int? = nil) {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        var members = memberIdentifiers
        members.removeAll { $0 == canonical }
        let target = (index ?? members.count).clamped(to: 0 ... members.count)
        members.insert(canonical, at: target)
        memberIdentifiers = members
    }

    public mutating func remove(_ identifier: String) {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        memberIdentifiers.removeAll { $0 == canonical }
    }

    public mutating func moveMember(from source: Int, to destination: Int) {
        guard memberIdentifiers.indices.contains(source) else { return }
        var members = memberIdentifiers
        let moved = members.remove(at: source)
        let target = destination.clamped(to: 0 ... members.count)
        members.insert(moved, at: target)
        memberIdentifiers = members
    }

    public func contains(_ identifier: String) -> Bool {
        memberIdentifiers.contains(MenuBarItemTag.canonicalPersistentIdentifier(identifier))
    }

    /// Whether a menu bar item is eligible for category assignment or the Other catch-all.
    public static func isCategorizable(_ item: MenuBarItem) -> Bool {
        !item.isControlItem
            && !item.isSystemClone
            && !item.isTransientControlCenterItem
            && !item.tag.isNativeOverflowControl
            && !item.tag.isThawOwnedNamespace
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case symbol
        case colorHex
        case triggerStyle
        case popupStyle
        case memberIdentifiers
    }
}
