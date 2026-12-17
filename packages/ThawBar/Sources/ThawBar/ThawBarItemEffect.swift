//
//  ThawBarItemEffect.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

extension ThawBarEffects {
    @MainActor
    func present(_ panel: NSPanel) {
        switch entrance(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        case .instant: panel.orderFrontRegardless()
        case .fade: PanelEntrance.present(panel, reduceMotion: true)
        case .slide: PanelEntrance.present(panel)
        }
    }

    @MainActor
    func animation(keyboard: Bool) -> Animation {
        let curve = switch motion {
        case .quick: ThawMotion.quick
        case .smooth: ThawMotion.settle
        case .spring: keyboard ? ThawMotion.quick : ThawMotion.interactive
        case .off: ThawMotion.instant
        }
        return curve.speed(boundedSpeed)
    }
}

/// Apply to the glyph only so neither scaling nor the moving highlight changes the hit area.
public struct ThawBarItemEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let effects: ThawBarEffects
    private let focused: Bool
    private let hovered: Bool
    private let pressed: Bool
    private let space: Namespace.ID?

    public init(effects: ThawBarEffects, focused: Bool, hovered: Bool, pressed: Bool, space: Namespace.ID?) {
        self.effects = effects
        self.focused = focused
        self.hovered = hovered
        self.pressed = pressed
        self.space = space
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
    }

    @ViewBuilder
    private var highlight: some View {
        let tint = effects.tint?.color ?? Color.accentColor
        switch effects.highlight {
        case .fill:
            Color.clear.thawGlass(.selection(tint, strength: pressed || focused ? .selected : .hover), in: shape)
        case .outline:
            shape.strokeBorder(tint, lineWidth: pressed ? 2.5 : 1.5)
        case .underline:
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Capsule().fill(tint).frame(height: pressed ? 3 : 2)
            }
        }
    }

    public func body(content: Content) -> some View {
        let active = focused || hovered
        content
            .background {
                if active, let space, effects.motion != .off, !reduceMotion {
                    highlight.matchedGeometryEffect(id: "focus", in: space)
                } else if active || pressed {
                    highlight
                }
            }
            .thawSelectionCue(isSelected: focused, in: shape)
            .scaleEffect(effects.scale(highlighted: active, pressed: pressed, reduceMotion: reduceMotion))
            .thawAnimation(effects.animation(keyboard: focused), value: active)
            .thawAnimation(ThawMotion.instant.speed(effects.boundedSpeed), value: pressed)
            .transaction { transaction in
                if effects.motion == .off {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
    }
}
