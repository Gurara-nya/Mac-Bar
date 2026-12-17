//
//  ThawBarEffects.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ThawUI

/// The bar's opening and item effects, shared with the interactive preview.
public nonisolated struct ThawBarEffects: Codable, Equatable, Sendable {
    public enum Opening: String, Codable, Sendable {
        case slide, fade, instant
    }

    public enum Motion: String, Codable, Sendable {
        case quick, smooth, spring, off
    }

    public enum Highlight: String, Codable, Sendable {
        case fill, outline, underline
    }

    public var opening = Opening.slide
    public var motion = Motion.spring
    public var highlight = Highlight.fill
    /// Nil follows the current system accent.
    public var tint: StoredColor?
    public var speed = 1.0
    public var magnification = 0.12

    public static let speedRange = 0.5 ... 2.0
    public static let magnificationRange = 0.0 ... 0.2

    public init() {}

    public var boundedSpeed: Double {
        min(Self.speedRange.upperBound, max(Self.speedRange.lowerBound, speed))
    }

    public var boundedMagnification: Double {
        min(Self.magnificationRange.upperBound, max(Self.magnificationRange.lowerBound, magnification))
    }

    func entrance(reduceMotion: Bool) -> Opening {
        reduceMotion && opening == .slide ? .fade : opening
    }

    func scale(highlighted: Bool, pressed: Bool, reduceMotion: Bool) -> Double {
        guard !reduceMotion, motion != .off else { return 1 }
        if pressed { return 0.96 }
        return highlighted ? 1 + boundedMagnification : 1
    }
}
