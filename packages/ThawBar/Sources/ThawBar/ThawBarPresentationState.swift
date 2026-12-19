//
//  ThawBarPresentationState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Observation

/// Observable presentation inputs shared between ThawBarHostingView and ThawBarContentView.
///
/// Updating this state in place lets SwiftUI animate continuous category switches and
/// List / Icon Bar mode transitions inside the same hosted view graph without tearing
/// down and recreating the root hierarchy.
@Observable
final class ThawBarPresentationState {
    var source: any ThawBarSource
    var screen: NSScreen
    var section: MenuBarSectionName
    var category: ThawBarCategoryPresentation?
    var switchDirection: ThawBarPanelMotion.SwitchDirection = .none

    init(
        source: any ThawBarSource,
        screen: NSScreen,
        section: MenuBarSectionName,
        category: ThawBarCategoryPresentation? = nil,
        switchDirection: ThawBarPanelMotion.SwitchDirection = .none
    ) {
        self.source = source
        self.screen = screen
        self.section = section
        self.category = category
        self.switchDirection = switchDirection
    }

    var contentIdentity: String {
        category?.id ?? section.rawValue
    }
}
