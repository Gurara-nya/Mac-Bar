//
//  ThawBarItemSource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel

/// Thaw's Thaw Bar source: the managed items of one section, folder, or category.
@MainActor
@Observable
final class ThawBarItemSource: ThawBarSource {
    private let appState: AppState
    private let section: MenuBarSection.Name
    private let folderMembers: [String]?
    private let categoryTarget: MenuBarCategoryTarget?
    /// Picks the Thaw icon's picture. Kept here because the control item publishes it through Combine, not Observation.
    private var visibleControlItemState: ControlItem.HidingState
    @ObservationIgnored private var visibleControlItemStateSubscription: AnyCancellable?

    init(
        appState: AppState,
        section: MenuBarSection.Name,
        folderMembers: [String]? = nil,
        categoryTarget: MenuBarCategoryTarget? = nil
    ) {
        self.appState = appState
        self.section = section
        self.folderMembers = folderMembers
        self.categoryTarget = categoryTarget
        let visibleControlItem = appState.menuBarManager.section(withName: .visible)?.controlItem
        visibleControlItemState = visibleControlItem?.state ?? .hideSection
        visibleControlItemStateSubscription = visibleControlItem?.$state.dropFirst().sink { [weak self] state in
            self?.visibleControlItemState = state
        }
    }

    convenience init(appState: AppState, categoryTarget: MenuBarCategoryTarget) {
        self.init(appState: appState, section: .hidden, folderMembers: nil, categoryTarget: categoryTarget)
    }

    func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
        if let categoryTarget {
            return appState.categoryManager.items(for: categoryTarget).map(ThawBarEntry.init)
        }
        return ThawBarItems.items(
            in: section,
            folderMembers: folderMembers,
            itemManager: appState.itemManager,
            menuBarManager: appState.menuBarManager
        )
        .map(ThawBarEntry.init)
    }

    var hasFoundItems: Bool {
        !appState.itemManager.hasNoManagedItems
    }

    /// The item's capture, or the icon that stands in for it, as Layout shows it.
    func picture(for entry: ThawBarEntry) -> MenuBarItemDisplayImage? {
        OverflowFallbackIcon.resolvedImage(
            for: entry.item,
            section: section,
            appState: appState,
            capturedImage: appState.imageCache.image(for: entry.item.tag),
            visibleControlItemState: visibleControlItemState
        )
    }

    var canShowPictures: Bool {
        !appState.imageCache.hasNoRenderableItems(in: section) || OverflowFallbackIcon.supportsMissingCaptureFallback(for: section)
    }

    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool {
        let outcome = await appState.itemManager.clickConcealedItem(item: entry.item, with: button, on: display)
        guard case .completed = outcome else {
            return false
        }
        // The item is in the menu bar now, so its picture can catch up with its icon.
        appState.imageCache.retakePictureAfterOpening(entry.item)
        return true
    }

    /// The same menu the Layout editor and search offer, plus a way into Layout.
    func menu(for entry: ThawBarEntry) -> NSMenu? {
        MenuBarSearchItemActions.menu(for: entry.item, appState: appState) { [appState] in
            appState.menuBarManager.thawBarPanelIfCreated?.close()
            MenuBarSearchItemActions.openSettings(appState: appState)
        }
    }

    /// Cached, because the bar asks on every draw and an app's name otherwise mints an NSRunningApplication.
    func name(for entry: ThawBarEntry) -> String {
        MenuBarItemDisplayName.displayName(for: entry.item)
    }

    /// Hidden and Always Hidden say they're empty and offer Layout; categories offer Manage Categories.
    var emptyState: ThawBarEmptyState? {
        if categoryTarget != nil {
            return ThawBarEmptyState(
                message: "No items in this category yet.",
                action: ThawBarAction(title: "Manage Categories") { [appState] in
                    appState.navigationState.requestedSettingsDisclosure = .layoutCategories
                    SettingsSearchNavigation.selectSidebarPane(.menuBarLayout, navigationState: appState.navigationState)
                    appState.prepareSettingsPresentation()
                    appState.activate(withPolicy: appState.userWindowActivationPolicy)
                    appState.openWindow(.settings)
                }
            )
        }
        guard section == .hidden || section == .alwaysHidden else {
            return nil
        }
        return ThawBarEmptyState(
            message: section == .alwaysHidden
                ? "Nothing in Always Hidden yet."
                : "Nothing in Hidden yet.",
            action: ThawBarAction(title: "Open Layout") { [appState] in
                HotkeyAction.toggleLayoutEditor.perform(appState: appState)
            }
        )
    }

    /// Missing permission is a common reason loading fails, so the failure row offers its settings.
    var failureAction: ThawBarAction? {
        ThawBarAction(title: "Check Permissions") { [appState] in
            appState.navigationState.settingsNavigationIdentifier = .privacy
            appState.activate(withPolicy: appState.userWindowActivationPolicy)
            appState.openWindow(.settings)
        }
    }
}
