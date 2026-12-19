//
//  ThawBarCategoryTransitionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
@testable import ThawBar

@MainActor
@Suite("Thaw Bar category motion")
struct ThawBarCategoryMotionTests {
    @Test("Direction follows horizontal travel across menu bar category triggers")
    func switchDirection() {
        #expect(ThawBarPanelMotion.direction(from: 600, to: 720) == .trailing)
        #expect(ThawBarPanelMotion.direction(from: 720, to: 600) == .leading)
        #expect(ThawBarPanelMotion.direction(from: 600, to: 600.5) == .none)
        #expect(ThawBarPanelMotion.direction(from: nil, to: 600) == .none)
        #expect(ThawBarPanelMotion.SwitchDirection.trailing.incomingSign == 1)
        #expect(ThawBarPanelMotion.SwitchDirection.leading.incomingSign == -1)
        #expect(ThawBarPanelMotion.SwitchDirection.none.incomingSign == 0)
    }

    @Test("Morph duration scales smoothly with travel distance and shortens under Reduce Motion")
    func morphDuration() {
        let start = CGRect(x: 400, y: 800, width: 240, height: 120)
        let near = CGRect(x: 460, y: 780, width: 240, height: 140)
        let far = CGRect(x: 1100, y: 700, width: 240, height: 220)

        let nearDuration = ThawBarPanelMotion.morphDuration(from: start, to: near, reduceMotion: false)
        let farDuration = ThawBarPanelMotion.morphDuration(from: start, to: far, reduceMotion: false)
        let reduced = ThawBarPanelMotion.morphDuration(from: start, to: far, reduceMotion: true)

        #expect(nearDuration >= 0.22 && nearDuration <= 0.30)
        #expect(farDuration >= nearDuration && farDuration <= 0.30)
        #expect(reduced == 0.08)
        #expect(ThawBarPanelMotion.dismissDuration(reduceMotion: false) == 0.13)
        #expect(ThawBarPanelMotion.dismissDuration(reduceMotion: true) == 0.08)
    }

    @Test("In-place morph requires the panel to already be visible on the same screen")
    func morphInPlaceConditions() {
        #expect(ThawBarPanelMotion.shouldMorphInPlace(wasVisible: true, sameScreen: true))
        #expect(!ThawBarPanelMotion.shouldMorphInPlace(wasVisible: false, sameScreen: true))
        #expect(!ThawBarPanelMotion.shouldMorphInPlace(wasVisible: true, sameScreen: false))
    }

    @Test("Category presentation equality compares display fields and ignores closures")
    func categoryPresentationEquality() {
        let first = ThawBarCategoryPresentation(
            id: "ai",
            title: "AI",
            symbol: "sparkles",
            accentColorHex: "#007AFF",
            popupStyle: .list,
            onTogglePopupStyle: {}
        )
        let second = ThawBarCategoryPresentation(
            id: "ai",
            title: "AI",
            symbol: "sparkles",
            accentColorHex: "#007AFF",
            popupStyle: .list,
            onTogglePopupStyle: nil
        )
        let iconMode = ThawBarCategoryPresentation(
            id: "ai",
            title: "AI",
            symbol: "sparkles",
            accentColorHex: "#007AFF",
            popupStyle: .iconBar
        )

        #expect(first == second)
        #expect(first != iconMode)
    }
}

@MainActor
@Suite("Thaw Bar category panel switching", .serialized, .scratchDefaults)
struct ThawBarCategoryPanelSwitchingTests {
    @Test("Switching between categories keeps the panel open and updates active category state")
    func switchingCategoriesStaysVisible() throws {
        let screen = try #require(NSScreen.main)
        let appState = AppState()
        let panel = ThawBarPanel()
        defer { panel.close() }
        panel.performSetup(
            with: appState,
            displayInvalidations: Empty<Void, Never>(completeImmediately: false),
            displaySettlements: Empty<EnvironmentChange, Never>(completeImmediately: false)
        )
        panel.dismissesOnOutsideClick = false

        let aiPresentation = ThawBarCategoryPresentation(id: "ai", title: "AI", symbol: "sparkles", popupStyle: .list)
        let toolPresentation = ThawBarCategoryPresentation(id: "tool", title: "Tool", symbol: "wrench.and.screwdriver", popupStyle: .list)
        let aiSource = ThawBarItemSource(appState: appState, categoryTarget: .other)
        let toolSource = ThawBarItemSource(appState: appState, categoryTarget: .other)

        panel.show(
            section: .hidden,
            on: screen,
            presentation: .category,
            openedFrom: CGRect(x: screen.frame.minX + 300, y: 0, width: 48, height: 24),
            category: aiPresentation,
            sourceOverride: aiSource
        )
        #expect(panel.isVisible)
        #expect(panel.presentation == .category)
        #expect(panel.activeCategoryID == "ai")
        #expect(appState.categoryManager.activeCategoryID == "ai")

        panel.show(
            section: .hidden,
            on: screen,
            presentation: .category,
            openedFrom: CGRect(x: screen.frame.minX + 420, y: 0, width: 56, height: 24),
            category: toolPresentation,
            sourceOverride: toolSource
        )
        #expect(panel.isVisible)
        #expect(panel.activeCategoryID == "tool")
        #expect(appState.categoryManager.activeCategoryID == "tool")

        let iconBar = ThawBarCategoryPresentation(id: "tool", title: "Tool", symbol: "wrench.and.screwdriver", popupStyle: .iconBar)
        panel.updateCategoryPresentation(iconBar)
        #expect(panel.isVisible)
        #expect(panel.activeCategoryID == "tool")

        panel.close()
        #expect(!panel.isVisible)
        #expect(panel.activeCategoryID == nil)
        #expect(appState.categoryManager.activeCategoryID == nil)
    }
}
