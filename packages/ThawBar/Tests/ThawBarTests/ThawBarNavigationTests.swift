//
//  ThawBarNavigationTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import ThawBar

@MainActor
@Suite("Thaw Bar navigation")
struct ThawBarNavigationTests {
    private let ids = ["a", "b", "c", "d", "e"]
    private let names = ["a": "Clock", "b": "Éditor", "c": "Echo", "d": "电池", "e": "1Password"]

    private func openedBar() -> ThawBarKeyboardFocus {
        let focus = ThawBarKeyboardFocus()
        focus.update(itemIDs: ids, arrangement: .grid(columns: 3))
        focus.begin()
        return focus
    }

    @Test("Home and End reveal their targets, but moving the pointer never scrolls the bar")
    func jumpsAndPointer() {
        let focus = openedBar()
        let opening = focus.scrollRequest
        focus.pointerEntered(1)
        #expect(focus.scrollRequest == opening)
        focus.jump(to: .last)
        #expect(focus.index == 4)
        #expect(focus.scrollRequest != opening)
        focus.jump(to: .first)
        #expect(focus.index == 0)
        focus.end()
        focus.jump(to: .last)
        #expect(focus.index == nil)
    }

    @Test("Pointer-only opens have one highlight and never take keyboard focus")
    func hover() {
        let focus = ThawBarKeyboardFocus()
        focus.update(itemIDs: ids, arrangement: .row)
        focus.pointerEntered(0)
        focus.pointerEntered(2)
        focus.pointerExited("a")
        #expect(focus.hoveredID == "c")
        #expect(focus.index == nil)
        focus.pointerExited("c")
        #expect(focus.hoveredID == nil)
        focus.pointerEntered(1)
        focus.update(itemIDs: ["a"], arrangement: .row)
        #expect(focus.hoveredID == nil)
        focus.pointerEntered(0)
        focus.begin()
        #expect(focus.hoveredID == nil)
        #expect(focus.index == 0)
    }

    @Test("A prefix narrows the choice, ignoring case and accents")
    func prefix() {
        let focus = openedBar()
        focus.type("E", at: 1, names: names)
        #expect(focus.index == 1)
        focus.type("c", at: 1.2, names: names)
        #expect(focus.index == 2)
        focus.type("x", at: 1.3, names: names)
        #expect(focus.index == 2, "a miss leaves the last selection alone")
    }

    @Test("The same initial cycles through the matches and wraps")
    func cycle() {
        let focus = openedBar()
        for (step, index) in [1, 2, 1].enumerated() {
            focus.type("e", at: Double(step) / 10, names: names)
            #expect(focus.index == index)
        }
    }

    @Test("A pause, navigation or reopening starts a new prefix")
    func resetPrefix() {
        let focus = openedBar()
        focus.type("e", at: 1, names: names)
        focus.type("c", at: 3, names: names)
        #expect(focus.index == 0)
        focus.type("e", at: 5, names: names)
        focus.move(dx: 1, dy: 0)
        focus.type("c", at: 5.1, names: names)
        #expect(focus.index == 0)
        focus.type("e", at: 7, names: names)
        focus.end()
        focus.begin()
        focus.type("c", at: 7.1, names: names)
        #expect(focus.index == 0)
    }

    @Test("Digits and non-Latin names work even when one item has no name")
    func unicode() {
        let focus = openedBar()
        focus.type("电", at: 1, names: names.filter { $0.key != "b" })
        #expect(focus.index == 3)
        focus.type("1", at: 2.5, names: names)
        #expect(focus.index == 4)
    }

    @Test("Focus and a requested right click follow the item across a reorder")
    func reorder() {
        let focus = openedBar()
        focus.jump(to: .last)
        focus.activate(secondary: true)
        focus.update(itemIDs: ids.reversed(), arrangement: .column)
        #expect(focus.index == 0)
        #expect(focus.focusedID == "e")
        focus.move(dx: 0, dy: 1)
        #expect(focus.index == 1)
        #expect(focus.activationRequest?.id == "e")
        #expect(focus.activationRequest?.secondary == true)
        focus.end()
        #expect(focus.activationRequest == nil)
    }

    @Test("An empty bar never activates, scrolls or remembers a partial name")
    func empty() {
        let focus = openedBar()
        focus.type("e", at: 1, names: names)
        focus.update(itemIDs: [], arrangement: .row)
        let request = focus.scrollRequest
        focus.jump(to: .last)
        focus.type("e", at: 1.1, names: names)
        focus.activate(secondary: true)
        #expect(focus.index == nil)
        #expect(focus.scrollRequest == request)
        #expect(focus.activationRequest == nil)
        focus.update(itemIDs: ids, arrangement: .row)
        focus.type("c", at: 1.2, names: names)
        #expect(focus.index == 0)
    }
}
