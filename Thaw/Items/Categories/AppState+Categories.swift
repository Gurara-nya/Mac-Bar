//
//  AppState+Categories.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

extension AppState {
    /// Owner of user-authored menu bar categories and their menu bar triggers.
    var categoryManager: MenuBarCategoryManager {
        groupFolders.categories
    }
}

/// Converts between sRGB #RRGGBB hex strings and AppKit / SwiftUI colors for category styling.
enum CategoryColorHex {
    static func nsColor(from hexString: String) -> NSColor? {
        let hex = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    static func swiftUIColor(from hexString: String) -> Color? {
        nsColor(from: hexString).map { Color(nsColor: $0) }
    }

    static func hexString(from color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
            .map { Int(($0 * 255).rounded()).clamped(to: 0 ... 255) }
        return String(format: "#%02X%02X%02X", components[0], components[1], components[2])
    }
}
