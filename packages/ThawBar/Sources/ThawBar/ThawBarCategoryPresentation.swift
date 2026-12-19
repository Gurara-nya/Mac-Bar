//
//  ThawBarCategoryPresentation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI

/// Describes the category currently presented inside a ThawBarPanel.
public struct ThawBarCategoryPresentation: Equatable {
    /// Stable identifier (custom category UUID string or "other") driving transitions.
    public let id: String

    /// Display name shown in the popup header.
    public let title: String

    /// SF Symbol drawn beside the header title.
    public let symbol: String

    /// Optional #RRGGBB accent color for the header symbol; nil uses the bar's ink.
    public let accentColorHex: String?

    /// Whether items render as a vertical Icon + Name list or the classic icon bar.
    public let popupStyle: MenuBarCategoryPopupStyle

    /// Called when the user clicks the List / Icon Bar mode toggle in the popup header.
    public let onTogglePopupStyle: (@MainActor () -> Void)?

    public init(
        id: String,
        title: String,
        symbol: String,
        accentColorHex: String? = nil,
        popupStyle: MenuBarCategoryPopupStyle = .list,
        onTogglePopupStyle: (@MainActor () -> Void)? = nil
    ) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.accentColorHex = accentColorHex
        self.popupStyle = popupStyle
        self.onTogglePopupStyle = onTogglePopupStyle
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
            && lhs.title == rhs.title
            && lhs.symbol == rhs.symbol
            && lhs.accentColorHex == rhs.accentColorHex
            && lhs.popupStyle == rhs.popupStyle
    }

    /// Parses a #RRGGBB hex string into a SwiftUI Color when valid.
    var accentColor: Color? {
        guard let raw = accentColorHex else { return nil }
        let hex = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        return Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0,
            opacity: 1
        )
    }
}
