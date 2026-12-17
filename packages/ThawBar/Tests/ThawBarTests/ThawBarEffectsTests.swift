//
//  ThawBarEffectsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import ThawBar

@Suite("Thaw Bar effects")
struct ThawBarEffectsTests {
    @Test("The default lift and press remain available with motion enabled")
    func normalMotion() {
        let effects = ThawBarEffects()
        #expect(effects.scale(highlighted: true, pressed: false, reduceMotion: false) == 1.12)
        #expect(effects.scale(highlighted: true, pressed: true, reduceMotion: false) == 0.96)
        #expect(effects.scale(highlighted: false, pressed: false, reduceMotion: false) == 1)
        #expect(effects.entrance(reduceMotion: false) == .slide)
    }

    @Test("System Reduce Motion removes movement without changing saved choices")
    func reduceMotion() {
        var effects = ThawBarEffects()
        effects.motion = .spring
        #expect(effects.scale(highlighted: true, pressed: false, reduceMotion: true) == 1)
        #expect(effects.scale(highlighted: true, pressed: true, reduceMotion: true) == 1)
        #expect(effects.entrance(reduceMotion: true) == .fade)
        #expect(effects.opening == .slide)
        effects.opening = .instant
        #expect(effects.entrance(reduceMotion: true) == .instant)
        effects.motion = .off
        #expect(effects.scale(highlighted: true, pressed: false, reduceMotion: false) == 1)
    }

    @Test("Stored effects round-trip and out-of-range settings stay within slider limits")
    func storage() throws {
        var effects = ThawBarEffects()
        effects.highlight = .underline
        effects.opening = .fade
        effects.motion = .smooth
        effects.magnification = 0.16
        effects.speed = 1.5
        let data = try JSONEncoder().encode(effects)
        #expect(try JSONDecoder().decode(ThawBarEffects.self, from: data) == effects)
        effects.speed = -1
        effects.magnification = 99
        #expect(effects.boundedSpeed == 0.5)
        #expect(effects.scale(highlighted: true, pressed: false, reduceMotion: false) == 1.2)
    }
}
