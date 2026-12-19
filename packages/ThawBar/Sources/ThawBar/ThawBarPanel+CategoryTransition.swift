//
//  ThawBarPanel+CategoryTransition.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import QuartzCore

extension ThawBarPanel {
    /// Dismisses the panel with a brief upward lift and fade.
    ///
    /// Clicking another category during the exit cancels the close and morphs
    /// directly into the newly chosen category without flashing.
    public func dismissAnimated(
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        guard isVisible else {
            close()
            return
        }
        dismissAnimationToken += 1
        let token = dismissAnimationToken
        isDismissingAnimated = true
        let duration = ThawBarPanelMotion.dismissDuration(reduceMotion: reduceMotion)

        if !reduceMotion, let content = contentView {
            let animation = CABasicAnimation(keyPath: "transform")
            animation.fromValue = NSValue(caTransform3D: CATransform3DIdentity)
            animation.toValue = NSValue(caTransform3D: ThawBarPanelMotion.dismissTransform(size: content.bounds.size))
            animation.duration = duration
            animation.timingFunction = ThawBarPanelMotion.dismissTimingFunction
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
            content.wantsLayer = true
            content.layer?.add(animation, forKey: Self.dismissTransformAnimationKey)
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = ThawBarPanelMotion.dismissTimingFunction
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.dismissAnimationToken == token else { return }
                self.resetDismissAnimationState()
                self.close()
            }
        }
    }

    /// Cancels an in-flight animated dismissal so an interrupted open or category switch
    /// continues seamlessly from the current on-screen state.
    func cancelDismissAnimation() {
        dismissAnimationToken += 1
        guard isDismissingAnimated else { return }
        resetDismissAnimationState()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.1
            context.timingFunction = ThawBarPanelMotion.morphTimingFunction
            animator().alphaValue = 1
        }
    }

    /// Removes the exit layer transform and restores clean state before closing or resuming.
    func resetDismissAnimationState() {
        isDismissingAnimated = false
        contentView?.layer?.removeAnimation(forKey: Self.dismissTransformAnimationKey)
    }

    /// Resizes and repositions the panel to fit its content, either instantaneously (cold open)
    /// or with a continuous frame morph anchored to the menu bar's bottom edge.
    func applyContentFrame(
        size ideal: CGSize,
        on screen: NSScreen,
        animated: Bool,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        guard let host else { return }
        let origin = floatingOrigin(
            forSize: ideal,
            location: host.location(on: screen.thawBarDisplayID),
            on: screen,
            host: host
        )
        let targetFrame = NSRect(origin: origin, size: ideal)
        guard targetFrame != frame else { return }

        guard animated else {
            frameAnimationToken += 1
            isAnimatingFrame = false
            targetAnimatedSize = nil
            setFrame(targetFrame, display: true, animate: false)
            return
        }

        animateFrameMorph(to: targetFrame, reduceMotion: reduceMotion)
    }

    private func animateFrameMorph(
        to targetFrame: NSRect,
        reduceMotion: Bool
    ) {
        frameAnimationToken += 1
        let token = frameAnimationToken
        isAnimatingFrame = true
        targetAnimatedSize = targetFrame.size
        let effects = host?.effects ?? ThawBarEffects()
        let effectiveReduceMotion = reduceMotion || effects.motion == .off
        let rawDuration = ThawBarPanelMotion.morphDuration(from: frame, to: targetFrame, reduceMotion: effectiveReduceMotion)
        let duration = rawDuration / effects.boundedSpeed

        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = ThawBarPanelMotion.morphTimingFunction
            context.allowsImplicitAnimation = true
            animator().setFrame(targetFrame, display: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.frameAnimationToken == token else { return }
                self.isAnimatingFrame = false
                self.targetAnimatedSize = nil
                self.invalidateShadow()
                if let screen = self.screen {
                    self.host?.barWillAppear(self, on: screen)
                }
            }
        }
    }

    static let dismissTransformAnimationKey = "thawBarCategoryDismissTransform"

    /// Captures continuity parameters when transitioning a panel that may already be open.
    struct ShowTransition {
        let morphInPlace: Bool
        let direction: ThawBarPanelMotion.SwitchDirection
    }

    func beginShowTransition(
        presentation: Presentation,
        on screen: NSScreen,
        iconFrame: CGRect?
    ) -> ShowTransition {
        let wasVisible = isVisible
        let previousAnchorX = openingIconFrame?.midX ?? (wasVisible ? frame.midX : nil)
        let sameScreen = self.screen?.thawBarDisplayID == screen.thawBarDisplayID
        let morphInPlace = ThawBarPanelMotion.shouldMorphInPlace(wasVisible: wasVisible, sameScreen: sameScreen)
            && (presentation == .category || presentation == .folder)
        let direction = morphInPlace ? ThawBarPanelMotion.direction(from: previousAnchorX, to: iconFrame?.midX) : .none
        if wasVisible {
            cancelDismissAnimation()
        }
        return ShowTransition(morphInPlace: morphInPlace, direction: direction)
    }

    /// Updates the currently shown category presentation in place (for example when toggling List / Icon Bar),
    /// smoothly morphing the panel's frame without closing or flashing.
    public func updateCategoryPresentation(_ category: ThawBarCategoryPresentation) {
        guard isVisible, presentation == .category, let hostingView = contentView as? ThawBarHostingView else {
            return
        }
        hostingView.presentationState.switchDirection = .none
        hostingView.presentationState.category = category
        activeCategoryID = category.id
        hostingView.layoutSubtreeIfNeeded()
        resizeToContent(animated: true)
    }

    func resetTransitionStateOnClose() {
        frameAnimationToken += 1
        dismissAnimationToken += 1
        isAnimatingFrame = false
        targetAnimatedSize = nil
        resetDismissAnimationState()
        activeCategoryID = nil
        openingIconFrame = nil
    }
}
