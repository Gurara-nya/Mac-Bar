//
//  MenuBarCategoryManager+StatusItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension MenuBarCategoryManager {
    func ownsWindowID(_ windowID: CGWindowID) -> Bool {
        statusItems.values.contains { $0.button?.window?.windowServerID == windowID }
    }

    /// Whether the pointer is currently on any category status button, so outside-click
    /// dismissal lets the button's click smoothly morph or toggle the popup instead of closing it first.
    func iconContainsPointer() -> Bool {
        let appKitPointer = NSEvent.mouseLocation
        for statusItem in statusItems.values {
            if let window = statusItem.button?.window {
                let frame = window.frame
                let column = window.screen.map { ControlItemHitColumn.appKit(frame, screenMaxY: $0.frame.maxY) } ?? frame
                if column.contains(appKitPointer) {
                    return true
                }
            }
        }
        guard let itemManager = appState?.itemManager, let pointer = MouseHelpers.locationCoreGraphics else {
            return false
        }
        return statusItems.keys.contains { target in
            itemManager.barBounds(ofThawItemNamed: MenuBarCategory.autosaveName(for: target))?.contains(pointer) == true
        }
    }

    func reconcileStatusItems() {
        guard createsStatusItems, appState != nil else { return }
        let activeTargets = categorySet.activeTargets
        let activeSet = Set(activeTargets)

        for (target, statusItem) in statusItems where !activeSet.contains(target) {
            NSStatusBar.system.removeStatusItem(statusItem)
            statusItems[target] = nil
        }

        // macOS inserts fresh status items from right to left, so creating in reverse order
        // seats new category buttons in authored left-to-right order (e.g. AI, Tool, Other).
        var labels: [String: String] = [:]
        for target in activeTargets.reversed() {
            let name = displayName(for: target)
            let statusItem = statusItems[target] ?? makeStatusItem(for: target)
            statusItem.button?.toolTip = name
            statusItem.button?.setAccessibilityLabel(name)
            applyButtonAppearance(to: target, statusItem: statusItem)
            labels[MenuBarCategory.autosaveName(for: target)] = name
        }
        defaults.set(labels, forKey: Self.labelsKey)
        updateButtonHighlights()
    }

    func updateButtonHighlights() {
        for (target, statusItem) in statusItems {
            statusItem.button?.highlight(activeCategoryID == target.id)
        }
    }

    func syncOpenPanelPresentation() {
        guard let appState,
              let panel = appState.menuBarManager.thawBarPanelIfCreated,
              panel.isVisible,
              panel.presentation == .category,
              let openID = panel.activeCategoryID
        else {
            return
        }
        guard let target = categorySet.activeTargets.first(where: { $0.id == openID }) else {
            panel.dismissAnimated()
            return
        }
        panel.updateCategoryPresentation(makePresentation(for: target))
    }

    private func makeStatusItem(for target: MenuBarCategoryTarget) -> NSStatusItem {
        let name = MenuBarCategory.autosaveName(for: target)
        UserDefaults.standard.set(true, forKey: "NSStatusItem Visible \(name)")
        UserDefaults.standard.set(true, forKey: "NSStatusItem VisibleCC \(name)")
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = name
        statusItem.button?.setAccessibilityIdentifier(name)
        statusItem.button?.identifier = NSUserInterfaceItemIdentifier(target.id)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(categoryButtonClicked(_:))
        statusItems[target] = statusItem
        assertWindowTitle(name, for: target, attempt: 0)
        diagLog.info("Created category trigger for \(target.id)")
        return statusItem
    }

    private func assertWindowTitle(_ name: String, for target: MenuBarCategoryTarget, attempt: Int) {
        guard let statusItem = statusItems[target] else { return }
        if let window = statusItem.button?.window {
            window.title = name
        } else if attempt < 20 {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                self?.assertWindowTitle(name, for: target, attempt: attempt + 1)
            }
        }
    }

    private func applyButtonAppearance(to target: MenuBarCategoryTarget, statusItem: NSStatusItem) {
        guard let button = statusItem.button else { return }
        let title = displayName(for: target)
        let style = displayTriggerStyle(for: target)
        let color = displayColorHex(for: target).flatMap(CategoryColorHex.nsColor(from:))
        let symbolImage = makeSymbolImage(named: displaySymbol(for: target), color: color)

        switch style {
        case .iconOnly:
            button.image = OwnStatusItemSpacing.padded(symbolImage)
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
            statusItem.length = NSStatusItem.variableLength
        case .textOnly:
            let attributed = makeAttributedTitle(title, color: color)
            button.image = nil
            button.imagePosition = .noImage
            button.attributedTitle = attributed
            statusItem.length = OwnStatusItemSpacing.padded(length: ceil(attributed.size().width) + 8)
        case .iconAndText:
            let attributed = makeAttributedTitle(" " + title, color: color)
            button.image = symbolImage
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.attributedTitle = attributed
            let iconWidth = symbolImage?.size.width ?? 0
            let contentWidth = iconWidth + attributed.size().width + 8
            statusItem.length = OwnStatusItemSpacing.padded(length: ceil(contentWidth))
        }
    }

    private func makeSymbolImage(named symbolName: String, color: NSColor?) -> NSImage? {
        let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: MenuBarCategory.defaultSymbol, accessibilityDescription: nil)
        let sized = base?.withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        if let color {
            let tinted = sized?.withSymbolConfiguration(.init(paletteColors: [color]))
            tinted?.isTemplate = false
            return tinted
        }
        sized?.isTemplate = true
        return sized
    }

    private func makeAttributedTitle(_ title: String, color: NSColor?) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.menuBarFont(ofSize: 0),
        ]
        if let color {
            attributes[.foregroundColor] = color
        }
        return NSAttributedString(string: title, attributes: attributes)
    }

    @objc private func categoryButtonClicked(_ sender: NSStatusBarButton) {
        guard let appState,
              let rawID = sender.identifier?.rawValue,
              let target = categorySet.activeTargets.first(where: { $0.id == rawID })
        else {
            return
        }
        let panel = appState.menuBarManager.thawBarPanel
        if panel.isVisible, !panel.isDismissingAnimated, panel.presentation == .category, panel.activeCategoryID == target.id {
            panel.dismissAnimated()
            return
        }
        guard let screen = sender.window?.screen ?? NSScreen.activeMenuBarScreenOrMain else { return }
        let anchorBounds = anchorBounds(for: target, buttonWindow: sender.window, on: screen, itemManager: appState.itemManager)
        let source = ThawBarItemSource(appState: appState, categoryTarget: target)
        panel.show(
            section: .hidden,
            on: screen,
            presentation: .category,
            openedFrom: anchorBounds,
            category: makePresentation(for: target),
            sourceOverride: source
        )
    }

    /// Prefers the AX cache's bounds, falling back to the status button window's live frame
    /// so freshly created categories still open right beneath their own menu bar button.
    private func anchorBounds(
        for target: MenuBarCategoryTarget,
        buttonWindow: NSWindow?,
        on screen: NSScreen,
        itemManager: MenuBarItemManager
    ) -> CGRect? {
        let autosaveName = MenuBarCategory.autosaveName(for: target)
        if let cached = itemManager.barBounds(ofThawItemNamed: autosaveName), cached.width > 0 {
            return cached
        }
        guard let windowFrame = buttonWindow?.frame, windowFrame.width > 0 else { return nil }
        return CGRect(
            x: windowFrame.minX,
            y: screen.frame.maxY - windowFrame.maxY,
            width: windowFrame.width,
            height: windowFrame.height
        )
    }
}
