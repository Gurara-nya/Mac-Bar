//
//  ThawBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawUI

/// The Thaw Bar: a panel under the menu bar that shows a section's items, or a folder's.
/// Its host supplies the items, settings, look and lifecycle hooks.
public final class ThawBarPanel: NSPanel {
    let diagLog = DiagLog(category: "ThawBarPanel")

    /// The app's settings, look and hooks, set by performSetup(host:spaceOrDisplayChanges:).
    public private(set) var host: (any ThawBarHost)?

    let pointerLocation: @MainActor () -> CGPoint?
    /// Tests answer this themselves; nil asks the host.
    private let pointerInEmptyMenuBarSpaceOverride: (@MainActor (NSScreen) -> Bool)?

    public private(set) var currentSection: MenuBarSectionName?

    public enum Presentation {
        /// A section's items: the panel owns the reveal.
        case section
        /// Folder items opened from their icon, with no section ownership.
        case folder
        /// Category items opened from a menu bar category trigger, with continuous morph transitions.
        case category
    }

    public private(set) var presentation = Presentation.section

    /// Members in folder order, set only for folder presentation.
    public private(set) var folderMemberIdentifiers: [String]?

    /// Active category identifier while presentation == .category.
    public internal(set) var activeCategoryID: String?

    /// Opening icon bounds in cache-global coordinates; its horizontal center overrides normal placement.
    var openingIconFrame: CGRect?

    /// The pointer's x when the bar opened at the pointer. Resizes reposition the panel, and
    /// re-reading a pointer that has since moved off empty menu bar space would resolve Dynamic
    /// to the Thaw icon, or to the right edge while that icon is hidden.
    private(set) var openingPointerX: CGFloat?

    /// Override configured placement with the pointer location.
    private(set) var hotkeyLocationOverride = false

    /// Suppress auto-hide when activating an inactive screen posts a notification racing with show().
    private(set) var lastShowTimestamp: ContinuousClock.Instant?

    /// Frame morph and animated dismiss state coordinated with ThawBarPanel+CategoryTransition.
    var isAnimatingFrame = false
    var targetAnimatedSize: CGSize?
    var frameAnimationToken: UInt64 = 0
    var dismissAnimationToken: UInt64 = 0
    public internal(set) var isDismissingAnimated = false

    private var cancellables = Set<AnyCancellable>()

    /// Background cache task started when the panel is shown.
    private var cacheTask: Task<Void, Never>?

    /// Stop repeated failed WindowServer measurements until the control item gets a new ID.
    var staleAnchorWindowID: CGWindowID?

    var clampReport = ThawBarClampReport()
    let anchorRetry = ThawBarAnchorRetry()

    /// Observe the lock setting through Observation rather than a Combine projection.
    private var lockPositionObservationTask: Task<Void, Never>?

    /// Global monitor that dismisses the panel on an outside click while shown.
    /// Global monitors cannot consume the click, so the app still receives it.
    var outsideClickMonitor: ThawBarEventMonitor?

    /// Watch unmodified Esc only while shown; from another app, close only when the pointer is over the bar.
    var escapeMonitor: ThawBarEventMonitor?

    /// The keyboard highlight, shared with the content view.
    let keyboardFocus = ThawBarKeyboardFocus()

    /// Take key focus for shortcut opens and every open under VoiceOver; other clicks keep the front app's focus.
    private var acceptsKeyboard = false

    var voiceOver = ThawBarVoiceOver()
    let pointerRest = PointerRest()

    public override var canBecomeKey: Bool {
        acceptsKeyboard
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let digits: [KeyCode] = [.one, .two, .three, .four, .five, .six, .seven, .eight, .nine]
        guard acceptsKeyboard, isKeyWindow, Modifiers(nsEventFlags: event.modifierFlags) == .command,
              let position = digits.firstIndex(of: KeyCode(rawValue: Int(event.keyCode)))
        else { return super.performKeyEquivalent(with: event) }
        return event.isARepeat || keyboardFocus.openItem(number: position + 1) || super.performKeyEquivalent(with: event)
    }

    public override func keyDown(with event: NSEvent) {
        if !acceptsKeyboard || !handleKeyDown(event) {
            super.keyDown(with: event)
        }
    }

    /// Presentation tests disable global outside-click dismissal so unrelated clicks cannot close the test panel.
    var dismissesOnOutsideClick = true

    /// Set while hide() asks the host to hide the section, so a host that calls hide() from there doesn't recurse.
    private var isAskingHostToHideSection = false

    deinit {
        lockPositionObservationTask?.cancel()
    }

    /// Tests inject the pointer and whether it is on empty menu bar space; nil asks the host.
    public init(
        pointerLocation: @escaping @MainActor () -> CGPoint? = { CGEvent(source: nil)?.unflippedLocation },
        pointerInEmptyMenuBarSpace: (@MainActor (NSScreen) -> Bool)? = nil
    ) {
        self.pointerLocation = pointerLocation
        self.pointerInEmptyMenuBarSpaceOverride = pointerInEmptyMenuBarSpace
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        self.title = String(localized: "\(Bundle.main.displayName) Bar")
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = true
        self.allowsToolTipsWhenApplicationIsInactive = true
        self.isFloatingPanel = true
        self.animationBehavior = .none
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.level = .mainMenu + 1
        self.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle, .moveToActiveSpace, .stationary]
        self.hidesOnDeactivate = false
        self.canHide = false
    }

    /// Whether the pointer is on empty menu bar space, which sends Dynamic placement to the pointer.
    func pointerInEmptyMenuBarSpace(on screen: NSScreen) -> Bool {
        if let pointerInEmptyMenuBarSpaceOverride {
            return pointerInEmptyMenuBarSpaceOverride(screen)
        }
        return host?.isPointerInEmptyMenuBarSpace(on: screen) ?? false
    }

    /// Takes the host and starts following its lock, and Space or display changes, which close a bar that
    /// has been up for a second.
    public func performSetup(host: any ThawBarHost, spaceOrDisplayChanges: some Publisher<Void, Never>) {
        self.host = host

        // Observations delivers the current lock value before subsequent changes.
        lockPositionObservationTask?.cancel()
        lockPositionObservationTask = Task { @MainActor [weak self, host] in
            let changes = Observations { host.isPositionLocked }
            for await locked in changes {
                guard let self else { return }
                isMovableByWindowBackground = !locked
            }
        }

        // Activating an inactive screen posts a screen change; don't let it close a bar opened under a second ago.
        spaceOrDisplayChanges
            .sink { [weak self] in
                guard
                    let self,
                    self.isVisible,
                    let ts = lastShowTimestamp,
                    ts.duration(to: .now) >= .seconds(1)
                else {
                    return
                }
                hide()
            }
            .store(in: &cancellables)

        publisher(for: \.frame).map(\.size)
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self, !isAnimatingFrame, let screen else {
                    return
                }
                updateOrigin(for: screen)
            }
            .store(in: &cancellables)
    }

    public func show(
        section: MenuBarSectionName,
        on screen: NSScreen,
        triggeredByHotkey: Bool = false,
        presentation: Presentation = .section,
        folderMembers: [String]? = nil,
        openedFrom iconFrame: CGRect? = nil,
        category: ThawBarCategoryPresentation? = nil,
        sourceOverride: (any ThawBarSource)? = nil
    ) {
        guard let host,
              let source = sourceOverride ?? host.makeSource(for: section, folderMembers: presentation == .folder ? folderMembers : nil)
        else {
            return
        }
        let transition = beginShowTransition(presentation: presentation, on: screen, iconFrame: iconFrame)
        self.presentation = presentation
        folderMemberIdentifiers = presentation == .folder ? folderMembers : nil
        activeCategoryID = presentation == .category ? category?.id : nil
        openingIconFrame = iconFrame
        host.barWillOpen(section: section)
        let location = host.location(on: screen.thawBarDisplayID)
        let opensAtPointer = Self.concreteLocation(
            for: location,
            pointerInEmptyMenuBarSpace: location == .dynamic && pointerInEmptyMenuBarSpace(on: screen),
            hasPointerLocation: pointerLocation() != nil,
            showsThawIcon: host.showsAnchorIcon
        ) == .mousePointer
        openingPointerX = opensAtPointer ? pointerLocation()?.x : nil
        logShow(on: screen, host: host)
        hotkeyLocationOverride = triggeredByHotkey && host.opensAtPointerFromShortcut
        staleAnchorWindowID = nil
        hasShadow = host.outline.castsShadow
        host.barPresentedDidChange(true)
        currentSection = section
        lastShowTimestamp = .now

        // A second show can replace the section without closing the panel.
        keyboardFocus.end()
        installContent(host: host, source: source, screen: screen, section: section, category: category, switchDirection: transition.direction)
        contentView?.layoutSubtreeIfNeeded()
        resizeToContent(on: screen, animated: transition.morphInPlace)
        host.barWillAppear(self, on: screen)

        if transition.morphInPlace {
            orderFrontRegardless()
        } else {
            host.effects.present(self)
        }
        host.categoryPanelDidChange(activeCategoryID: activeCategoryID)

        acceptsKeyboard = triggeredByHotkey || voiceOver.isRunning()
        acceptsMouseMovedEvents = acceptsKeyboard
        if acceptsKeyboard {
            pointerRest.rest()
            makeKey()
            keyboardFocus.onLateHighlight = { [weak self] in self?.announceHighlight() }
            keyboardFocus.begin()
            announceHighlight(openingWith: title)
        }
        installOutsideClickMonitor()
        startRefreshAfterOpening(host: host)
    }

    public func hide() {
        if presentation == .section, let name = currentSection, !isAskingHostToHideSection {
            isAskingHostToHideSection = true
            defer { isAskingHostToHideSection = false }
            host?.hideSection(name, closing: self)
        }
        close()
    }

    public override func close() {
        let closingSection = currentSection
        CustomTooltipPanel.shared.dismiss()
        cacheTask?.cancel()
        cacheTask = nil
        anchorRetry.cancel()
        outsideClickMonitor?.stop()
        outsideClickMonitor = nil
        escapeMonitor?.stop()
        escapeMonitor = nil
        acceptsKeyboard = false
        keyboardFocus.end()
        resetTransitionStateOnClose()
        // Keep the hosting graph for the next open; show() replaces its inputs instead of rebuilding.
        currentSection = nil
        let ownedSection = presentation == .section
        presentation = .section
        host?.categoryPanelDidChange(activeCategoryID: nil)
        host?.barPresentedDidChange(false)
        PanelEntrance.dismiss(self)
        super.close()
        host?.barDidClose(owningSection: ownedSection ? closingSection : nil)
    }
}

extension ThawBarPanel {
    private func logShow(on screen: NSScreen, host: any ThawBarHost) {
        let menuBarHeight = host.menuBarHeight(on: screen)
        diagLog.notice("""
        show: window=\(windowNumber) screen=\(screen.thawBarDisplayID) \
        backingScaleFactor=\(Double(screen.backingScaleFactor)) \
        hasNotch=\(host.hasNotch(screen)) \
        menuBarHeight=\(Double(menuBarHeight)) \
        frame=\(screen.frame.debugDescription) \
        visibleFrame=\(screen.visibleFrame.debugDescription)
        """)
    }

    /// Show cached data immediately; Observation renders background updates as they arrive.
    private func installContent(
        host: any ThawBarHost,
        source: any ThawBarSource,
        screen: NSScreen,
        section: MenuBarSectionName,
        category: ThawBarCategoryPresentation?,
        switchDirection: ThawBarPanelMotion.SwitchDirection
    ) {
        let inputs = ThawBarHostingView.Inputs(
            host: host,
            source: source,
            keyboardFocus: keyboardFocus,
            panel: self,
            screen: screen,
            section: section,
            category: category,
            switchDirection: switchDirection
        )
        if let hostingView = contentView as? ThawBarHostingView {
            hostingView.update(inputs)
        } else {
            contentView = ThawBarHostingView(inputs)
        }
    }

    private func startRefreshAfterOpening(host: any ThawBarHost) {
        // Non-section items are never on the bar, so there is nothing to refresh.
        guard presentation == .section else {
            cacheTask?.cancel()
            cacheTask = nil
            return
        }

        // Cancel background refresh on close to avoid retaining the host's state.
        cacheTask?.cancel()
        cacheTask = Task { [weak host] in
            await host?.refreshAfterOpening()
        }
    }

    func resizeToContent(on targetScreen: NSScreen? = nil, animated: Bool = false) {
        guard let contentView, let screen = targetScreen ?? screen else { return }
        let ideal = contentView.intrinsicContentSize
        guard ideal.width.isFinite, ideal.height.isFinite, ideal.width > 0, ideal.height > 0 else { return }
        guard ideal != frame.size || targetScreen != nil else { return }
        applyContentFrame(size: ideal, on: screen, animated: animated)
    }
}
