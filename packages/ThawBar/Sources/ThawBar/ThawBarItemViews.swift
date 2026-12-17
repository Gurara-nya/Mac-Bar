//
//  ThawBarItemViews.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import SwiftUI
import ThawUI

// MARK: - ThawBarItemView

struct ThawBarItemView: View {
    private static let diagLog = DiagLog(category: "ThawBar.ItemView")

    let source: any ThawBarSource
    let host: any ThawBarHost
    /// The bar the item is on, which a click waits to close before opening the item.
    weak var panel: ThawBarPanel?

    let entry: ThawBarEntry
    let section: MenuBarSectionName
    let displayID: CGDirectDisplayID
    /// The menu bar height glyphs fit to, and the Thaw Bar's item size.
    let sizing: ThawBarItemSize
    let tooltipDelay: TimeInterval
    let displayImage: MenuBarItemDisplayImage?
    var isKeyboardFocused = false
    var isHovered = false
    var focusSpace: Namespace.ID?
    var activationRequest: ThawBarKeyboardFocus.Activation?
    var onHover: (Bool) -> Void = { _ in /* Standalone items have no shared highlight. */ }

    @State private var isPressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isHighlighted: Bool {
        isKeyboardFocused || isHovered
    }

    private var leftClickAction: () -> Void {
        clickAction(with: .left)
    }

    private var rightClickAction: () -> Void {
        clickAction(with: .right)
    }

    /// Built when Option-right-click happens; nil leaves the click to the item's app.
    var thawMenuProvider: () -> NSMenu? {
        let entry = self.entry
        return { [source] in
            source.menu(for: entry)
        }
    }

    func clickAction(with button: CGMouseButton) -> () -> Void {
        // Bind the values out of self before the closure: reading self.entry
        // inside it would retain the view and defeat the weak host capture.
        let entry = self.entry
        let section = self.section
        let displayID = self.displayID
        return { [source, weak host, weak panel] in
            guard let host else {
                return
            }
            let clickStartTime = ContinuousClock.now
            ThawBarItemView.diagLog.debug("click(\(button == .left ? "left" : "right")): user clicked \(entry.item.logString)")
            let panel = panel
            host.hideSection(section, closing: panel)
            Task {
                // Wait for the panel to close (KVO on isVisible) before
                // checking item visibility.
                await panel?.waitUntilClosed(timeout: .milliseconds(200))
                let opened = await source.open(entry, with: button, on: displayID)
                let (seconds, attoseconds) = clickStartTime.duration(to: .now).components
                let milliseconds = Int(Double(seconds) * 1000 + Double(attoseconds) / 1_000_000_000_000_000)
                ThawBarItemView.diagLog.debug("click(\(button == .left ? "left" : "right")): completed in \(milliseconds)ms, opened: \(opened) (macOS 27 concealed-item path)")
            }
        }
    }

    private var glyphScale: CGFloat {
        guard !reduceMotion else { return 1 }
        if isPressed { return 0.96 }
        return isHighlighted ? 1.12 : 1
    }

    private var highlightShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
    }

    @ViewBuilder
    private var highlight: some View {
        if isHighlighted || isPressed {
            let fill = Color.clear.thawGlass(
                .selection(.accentColor, strength: isPressed || isKeyboardFocused ? .selected : .hover),
                in: highlightShape
            )
            if isHighlighted, let focusSpace {
                fill.matchedGeometryEffect(id: "focus", in: focusSpace)
            } else {
                fill
            }
        }
    }

    var body: some View {
        if let image = displayImage {
            // Colour icons keep their own colours so they stay recognizable;
            // single-ink captures take the bar's ink, since the bar they were
            // cropped from can be the opposite brightness of this one.
            MenuBarItemGlyph(
                image: image,
                fittingHeight: sizing.fittingHeight,
                reinksCaptures: true,
                trimsCapturePadding: sizing.trimsCapturePadding,
                drawnSize: sizing.glyphSize(for: image)
            )
            .contentShape(Rectangle())
            .background { highlight }
            .thawSelectionCue(isSelected: isKeyboardFocused, in: highlightShape)
            .scaleEffect(glyphScale)
            .thawAnimation(ThawMotion.instant, value: isPressed)
            .onChange(of: activationRequest) { _, request in
                guard let request, request.id == entry.id else { return }
                clickAction(with: request.secondary ? .right : .left)()
            }
            .overlay {
                ThawBarItemClickView(
                    item: entry.item,
                    name: source.name(for: entry),
                    tooltipDelay: tooltipDelay,
                    leftClickAction: leftClickAction,
                    rightClickAction: rightClickAction,
                    onHover: onHover,
                    thawMenuProvider: thawMenuProvider,
                    onPress: { isPressed = $0 }
                )
            }
            // The source caches names: an app's name mints an NSRunningApplication
            // per call, faster than the autorelease pool drains here.
            .accessibilityLabel(source.name(for: entry))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, leftClickAction)
            .accessibilityAction(named: "Click", leftClickAction)
            .accessibilityAction(named: "Right-click", rightClickAction)
        }
    }
}

// MARK: - ThawBarItemClickView

struct ThawBarItemClickView: NSViewRepresentable {
    final class Represented: NSView {
        private static let diagLog = DiagLog(category: "ThawBar.ItemView")

        var item: MenuBarItem
        /// The item's name, shown in its tooltip.
        var name: String
        var tooltipDelay: TimeInterval

        var leftClickAction: () -> Void
        var rightClickAction: () -> Void
        var onHover: (Bool) -> Void

        private var leftPress = ThawBarItemPress()
        private var rightPress = ThawBarItemPress()
        /// Told when a press starts, and when it ends or turns into a drag of the panel.
        var onPress: (Bool) -> Void = { _ in /* Set by the SwiftUI side. */ }

        /// The name comes from the bar's source, which caches it, so the continuous
        /// updateNSView calls do not leak an NSRunningApplication per tick.
        private lazy var tooltipController = CustomTooltipController(
            text: name,
            view: self
        )
        private var tooltipTrackingArea: NSTrackingArea?

        init(
            item: MenuBarItem,
            name: String,
            tooltipDelay: TimeInterval,
            leftClickAction: @escaping () -> Void,
            rightClickAction: @escaping () -> Void,
            onHover: @escaping (Bool) -> Void
        ) {
            self.item = item
            self.name = name
            self.tooltipDelay = tooltipDelay
            self.leftClickAction = leftClickAction
            self.rightClickAction = rightClickAction
            self.onHover = onHover
            super.init(frame: .zero)
        }

        func update(
            item: MenuBarItem,
            name: String,
            tooltipDelay: TimeInterval,
            leftClickAction: @escaping () -> Void,
            rightClickAction: @escaping () -> Void,
            onHover: @escaping (Bool) -> Void
        ) {
            self.item = item
            self.name = name
            self.tooltipDelay = tooltipDelay
            self.leftClickAction = leftClickAction
            self.rightClickAction = rightClickAction
            self.onHover = onHover
            tooltipController.text = name
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tooltipTrackingArea {
                removeTrackingArea(tooltipTrackingArea)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            tooltipTrackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            if let panel = window as? ThawBarPanel, panel.canBecomeKey, !panel.pointerRest.hasMoved() {
                return
            }
            tooltipController.scheduleShow(delay: tooltipDelay)
            onHover(true)
        }

        override func mouseMoved(with event: NSEvent) {
            super.mouseMoved(with: event)
            // The pointer can start moving without leaving the item that scrolled under it.
            if let panel = window as? ThawBarPanel, panel.canBecomeKey, panel.pointerRest.hasMoved() {
                onHover(true)
            }
        }

        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            tooltipController.cancel()
            onHover(false)
            onPress(false)
        }

        override func mouseDown(with event: NSEvent) {
            super.mouseDown(with: event)
            tooltipController.cancel()
            leftPress.began(at: NSEvent.mouseLocation)
            Self.diagLog.debug("press(left): began on \(item.logString)")
            onPress(true)
        }

        override func mouseDragged(with event: NSEvent) {
            super.mouseDragged(with: event)
            if leftPress.isActive, !leftPress.isClick(at: NSEvent.mouseLocation) {
                onPress(false)
            }
        }

        override func rightMouseDown(with event: NSEvent) {
            // Option-right-click is Thaw's own menu for the item; a plain
            // right-click still goes to the app's secondary menu.
            if event.modifierFlags.contains(.option), let menu = thawMenu() {
                tooltipController.cancel()
                NSMenu.popUpContextMenu(menu, with: event, for: self)
                return
            }
            super.rightMouseDown(with: event)
            tooltipController.cancel()
            rightPress.began(at: NSEvent.mouseLocation)
        }

        /// The item menu every Thaw surface offers. See LayoutBarItemMenu.
        var thawMenuProvider: (() -> NSMenu?)?

        private func thawMenu() -> NSMenu? {
            thawMenuProvider?()
        }

        override func mouseUp(with event: NSEvent) {
            super.mouseUp(with: event)
            let pressBegan = leftPress.isActive
            let isClick = leftPress.isClick(at: NSEvent.mouseLocation)
            leftPress.ended()
            onPress(false)
            if isClick {
                leftClickAction()
            } else {
                // Says why a press that reached the item opened nothing.
                Self.diagLog.debug("press(left): released on \(item.logString) without a click (press began here: \(pressBegan))")
            }
        }

        override func rightMouseUp(with event: NSEvent) {
            super.rightMouseUp(with: event)
            let isClick = rightPress.isClick(at: NSEvent.mouseLocation)
            rightPress.ended()
            if isClick {
                rightClickAction()
            }
        }
    }

    let item: MenuBarItem
    let name: String
    let tooltipDelay: TimeInterval

    let leftClickAction: () -> Void
    let rightClickAction: () -> Void
    let onHover: (Bool) -> Void

    /// Builds Thaw's item menu on demand. Nil where no app state is at hand.
    var thawMenuProvider: (() -> NSMenu?)?
    var onPress: (Bool) -> Void = { _ in /* Callers without a pressed look ignore presses. */ }

    func makeNSView(context _: Context) -> Represented {
        let view = Represented(
            item: item,
            name: name,
            tooltipDelay: tooltipDelay,
            leftClickAction: leftClickAction,
            rightClickAction: rightClickAction,
            onHover: onHover
        )
        view.thawMenuProvider = thawMenuProvider
        view.onPress = onPress
        return view
    }

    func updateNSView(_ nsView: Represented, context _: Context) {
        // Keep the backing NSView in sync with SwiftUI updates; tooltip text,
        // tooltip timing, and click handlers can all change after creation.
        nsView.update(
            item: item,
            name: name,
            tooltipDelay: tooltipDelay,
            leftClickAction: leftClickAction,
            rightClickAction: rightClickAction,
            onHover: onHover
        )
        nsView.thawMenuProvider = thawMenuProvider
        nsView.onPress = onPress
    }
}
