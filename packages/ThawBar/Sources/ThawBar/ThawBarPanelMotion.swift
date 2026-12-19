//
//  ThawBarPanelMotion.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import QuartzCore

/// Pure timing and geometry rules for continuous ThawBarPanel category morphs and dismissals.
public nonisolated enum ThawBarPanelMotion {
    /// Horizontal slide direction when switching from one open menu bar trigger to another.
    public enum SwitchDirection: Equatable, Sendable {
        case leading
        case trailing
        case none

        /// Signed offset multiplier for incoming content (+1 enters from right, -1 from left).
        public var incomingSign: CGFloat {
            switch self {
            case .trailing: 1
            case .leading: -1
            case .none: 0
            }
        }
    }

    /// Distance-adaptive morph curve: smooth, critically-damped ease-out feel.
    public static var morphTimingFunction: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
    }

    /// Fast ease-in curve for lifting and fading out on dismiss.
    public static var dismissTimingFunction: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)
    }

    /// Horizontal travel direction between two menu bar anchor X coordinates.
    public static func direction(
        from previousAnchorX: CGFloat?,
        to nextAnchorX: CGFloat?,
        tolerance: CGFloat = 1
    ) -> SwitchDirection {
        guard let previousAnchorX, let nextAnchorX else { return .none }
        let delta = nextAnchorX - previousAnchorX
        if delta > tolerance {
            return .trailing
        }
        if delta < -tolerance {
            return .leading
        }
        return .none
    }

    /// Whether an already-open panel on the same screen should morph continuously
    /// instead of replaying a cold entrance from zero alpha.
    public static func shouldMorphInPlace(wasVisible: Bool, sameScreen: Bool) -> Bool {
        wasVisible && sameScreen
    }

    /// Adaptive duration in seconds for morphing the panel frame between targets.
    public static func morphDuration(
        from currentFrame: CGRect,
        to targetFrame: CGRect,
        reduceMotion: Bool
    ) -> TimeInterval {
        if reduceMotion {
            return 0.08
        }
        let horizontal = abs(targetFrame.midX - currentFrame.midX)
        let sizeDelta = hypot(
            targetFrame.width - currentFrame.width,
            targetFrame.height - currentFrame.height
        )
        let travel = horizontal + sizeDelta * 0.5
        return 0.22 + min(Double(travel) / 2200.0, 0.08)
    }

    /// Duration in seconds for an animated category popup dismissal.
    public static func dismissDuration(reduceMotion: Bool) -> TimeInterval {
        reduceMotion ? 0.08 : 0.13
    }

    /// Subtle lift toward the menu bar around top-center used during animated dismissal.
    public static func dismissTransform(size: CGSize) -> CATransform3D {
        let lift: CGFloat = 4
        let scale: CGFloat = 0.98
        let toTopCenter = CATransform3DMakeTranslation(-size.width / 2, -size.height, 0)
        let scaled = CATransform3DConcat(toTopCenter, CATransform3DMakeScale(scale, scale, 1))
        return CATransform3DConcat(scaled, CATransform3DMakeTranslation(size.width / 2, size.height + lift, 0))
    }
}
