//
//  ThawBarHostingView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI

final class ThawBarHostingView: NSHostingView<ThawBarContentView> {
    override var safeAreaInsets: NSEdgeInsets {
        NSEdgeInsets()
    }

    /// Observable presentation state mutated on switches so SwiftUI animates transitions in place.
    let presentationState: ThawBarPresentationState

    /// The size the panel was last fitted to. See ThawBarContentFit.
    private var contentFit = ThawBarContentFit()

    override func layout() {
        super.layout()
        let ideal = intrinsicContentSize
        guard let panel = window as? ThawBarPanel else {
            return
        }
        if panel.isAnimatingFrame, let target = panel.targetAnimatedSize, target == ideal {
            return
        }
        let referenceSize = panel.targetAnimatedSize ?? panel.frame.size
        guard contentFit.needsResize(ideal: ideal, frameSize: referenceSize) else {
            return
        }
        let shouldAnimate = panel.isVisible && (panel.presentation == .category || panel.presentation == .folder)
        panel.resizeToContent(animated: shouldAnimate)
        // Without a screen the panel did not resize, so the next pass tries again.
        if panel.screen != nil {
            contentFit.noteResize(ideal: ideal, frameSize: panel.targetAnimatedSize ?? panel.frame.size)
        }
    }

    /// What one showing of the Thaw Bar is built from.
    struct Inputs {
        let host: any ThawBarHost
        let source: any ThawBarSource
        let keyboardFocus: ThawBarKeyboardFocus
        /// The bar the content is in; weak, because the panel holds this view.
        weak var panel: ThawBarPanel?
        let screen: NSScreen
        let section: MenuBarSectionName
        var category: ThawBarCategoryPresentation?
        var switchDirection: ThawBarPanelMotion.SwitchDirection = .none
    }

    init(_ inputs: Inputs) {
        let state = ThawBarPresentationState(
            source: inputs.source,
            screen: inputs.screen,
            section: inputs.section,
            category: inputs.category,
            switchDirection: inputs.switchDirection
        )
        presentationState = state
        super.init(
            rootView: ThawBarContentView(
                host: inputs.host,
                presentationState: state,
                keyboardFocus: inputs.keyboardFocus,
                panel: inputs.panel
            )
        )
    }

    /// Update observable inputs in place so SwiftUI preserves the view graph and animates switches.
    func update(_ inputs: Inputs) {
        presentationState.switchDirection = inputs.switchDirection
        presentationState.source = inputs.source
        presentationState.screen = inputs.screen
        presentationState.section = inputs.section
        presentationState.category = inputs.category
        contentFit = ThawBarContentFit()
    }

    /// Resolve names only when typing, so live picture updates do no extra work.
    func itemNames() -> [String: String] {
        let entries = presentationState.source.entries(on: presentationState.screen.thawBarDisplayID)
        return entries.reduce(into: [:]) { names, entry in
            names[entry.id] = presentationState.source.name(for: entry)
        }
    }

    /// VoiceOver should read the selected item even if the source has just reordered.
    func itemName(for id: String) -> String? {
        let entries = presentationState.source.entries(on: presentationState.screen.thawBarDisplayID)
        guard let entry = entries.first(where: { $0.id == id }) else { return nil }
        return presentationState.source.name(for: entry)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @available(*, unavailable)
    required init(rootView _: ThawBarContentView) {
        fatalError("init(rootView:) has not been implemented")
    }

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        return true
    }
}
