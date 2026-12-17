//
//  ThawBarKeyboardFocus.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation

/// Which Thaw Bar item the keyboard has highlighted, when a shortcut
/// opened the bar or VoiceOver is running.
///
/// The panel takes key focus only then, so the arrow keys move this
/// highlight instead of reaching the frontmost app, and Return or Space
/// clicks the highlighted item. A click open without VoiceOver never takes
/// focus, and index stays nil.
@MainActor
@Observable
final class ThawBarKeyboardFocus {
    /// How the arrow keys map onto the layout.
    enum Arrangement: Equatable {
        /// One row: left and right move; up and down do nothing.
        case row
        /// One column: every arrow moves one item.
        case column
        /// Rows of this many items: left and right move one, up and down one row.
        case grid(columns: Int)
    }

    enum Edge {
        case first, last
    }

    /// SwiftUI may draw a different selection before the click is delivered.
    struct Activation: Equatable {
        let id: String
        let secondary: Bool
        let sequence: Int
    }

    /// A bar opened by a click tracks one hover even when an exit
    /// arrives after the next entry.
    private(set) var hoveredID: String?
    private(set) var index: Int?
    private(set) var activationRequest: Activation?
    /// A key can bring the same item back into view after a manual scroll.
    private(set) var scrollRequest = 0

    private var itemIDs = [String]()
    private var arrangement = Arrangement.row
    private var isInUse = false
    @ObservationIgnored private var readings = [String: [String]]()
    private var prefix = ""
    private var lastTyped: TimeInterval?
    /// Runs when items arrive after begin found none, so the panel can announce the first one.
    @ObservationIgnored var onLateHighlight: () -> Void = {}

    /// Match the rendered item by identity even before the new order reaches update.
    var focusedID: String? {
        guard let index, itemIDs.indices.contains(index) else { return nil }
        return itemIDs[index]
    }

    func begin() {
        hoveredID = nil
        isInUse = true
        jump(to: .first)
    }

    func end() {
        isInUse = false
        hoveredID = nil
        index = nil
        activationRequest = nil
        readings.removeAll()
        prefix = ""
    }

    /// Keep the same item across refreshes, falling back to its slot if it left.
    func update(itemIDs: [String], arrangement: Arrangement) {
        let previous = focusedID
        self.itemIDs = itemIDs
        self.arrangement = arrangement
        if let hoveredID, !itemIDs.contains(hoveredID) {
            self.hoveredID = nil
        }
        guard isInUse else { return }
        prefix = ""
        guard !itemIDs.isEmpty else {
            index = nil
            return
        }
        let next = previous.flatMap { itemIDs.firstIndex(of: $0) } ?? min(index ?? 0, itemIDs.count - 1)
        reveal(next)
        if previous == nil {
            onLateHighlight()
        }
    }

    private func reveal(_ target: Int) {
        index = target
        scrollRequest += 1
    }

    func jump(to edge: Edge) {
        prefix = ""
        guard isInUse, !itemIDs.isEmpty else { return }
        reveal(edge == .first ? 0 : itemIDs.count - 1)
    }

    func move(dx: Int, dy: Int) {
        prefix = ""
        guard let index else { return }
        let step = switch arrangement {
        case .row: dx
        case .column: dx + dy
        case let .grid(columns): dx + dy * max(1, columns)
        }
        guard step != 0 else { return }
        reveal(min(itemIDs.count - 1, max(0, index + step)))
    }

    /// A repeated initial visits the next match. More letters narrow the match
    /// starting at the current item, even when several items have the same name.
    func type(_ text: String, at time: TimeInterval, names: [String: String]) {
        guard let index, !text.isEmpty else { return }
        if let lastTyped, !(0 ..< 0.8).contains(time - lastTyped) {
            prefix = ""
        }
        let cycling = prefix.caseInsensitiveCompare(text) == .orderedSame
        let query = cycling ? text : prefix + text
        let start = cycling ? index + 1 : index
        // A literal match anywhere in the bar wins over a transliteration.
        let order = (start ..< start + itemIDs.count).map { $0 % itemIDs.count }
        func matches(_ value: String) -> Bool {
            value.range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current) != nil
        }
        let literal = order.first { names[itemIDs[$0]].map(matches) == true }
        guard let target = literal ?? order.first(where: { position in
            guard let name = names[itemIDs[position]] else { return false }
            return pinyin(for: name).contains(where: matches)
        }) else {
            prefix = ""
            return
        }
        prefix = query
        lastTyped = time
        reveal(target)
    }

    /// Cache at most one bar session. Apple's transliterator separates syllables with spaces.
    private func pinyin(for name: String) -> [String] {
        if let cached = readings[name] { return cached }
        guard name.unicodeScalars.contains(where: { (0x3400 ... 0x9FFF).contains($0.value) }),
              let latin = name.applyingTransform(StringTransform("Han-Latin"), reverse: false)
        else { return [] }
        let words = latin.split(whereSeparator: \.isWhitespace)
        let forms = [words.joined(), String(words.compactMap(\.first))]
        readings[name] = forms
        return forms
    }

    /// Command and a digit count from the first item in reading order.
    func openItem(number: Int) -> Bool {
        guard isInUse, (1 ... 9).contains(number), number <= itemIDs.count else { return false }
        prefix = ""
        reveal(number - 1)
        activate()
        return true
    }

    func pointerEntered(_ newIndex: Int) {
        guard itemIDs.indices.contains(newIndex) else { return }
        if !isInUse {
            hoveredID = itemIDs[newIndex]
        } else if index != newIndex {
            prefix = ""
            index = newIndex
        }
    }

    func pointerExited(_ id: String) {
        if hoveredID == id {
            hoveredID = nil
        }
    }

    func activate(secondary: Bool = false) {
        guard let focusedID else { return }
        activationRequest = Activation(id: focusedID, secondary: secondary, sequence: (activationRequest?.sequence ?? 0) + 1)
    }
}
