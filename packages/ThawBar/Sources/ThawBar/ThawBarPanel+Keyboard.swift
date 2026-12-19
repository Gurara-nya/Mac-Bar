//
//  ThawBarPanel+Keyboard.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

extension ThawBarPanel {
    func handleKeyDown(_ event: NSEvent) -> Bool {
        let key = KeyCode(rawValue: Int(event.keyCode))
        let modifiers = Modifiers(nsEventFlags: event.modifierFlags)
        if key == .returnKey || key == .keypadEnter || key == .space {
            let secondary = modifiers == .control && key != .space
            guard modifiers.isEmpty || secondary else { return false }
            if !event.isARepeat {
                keyboardFocus.activate(secondary: secondary)
            }
            return true
        }

        let previous = keyboardFocus.index
        if !navigate(key, modifiers: modifiers) {
            guard modifiers.isEmpty || modifiers == .shift,
                  let text = event.characters, !text.isEmpty, text.allSatisfy({ $0.isLetter || $0.isNumber }),
                  let view = contentView as? ThawBarHostingView
            else { return false }
            guard !event.isARepeat else { return true }
            keyboardFocus.type(text, at: event.timestamp, names: view.itemNames())
        }
        pointerRest.rest()
        if keyboardFocus.index != previous {
            announceHighlight()
        }
        return true
    }

    private func navigate(_ key: KeyCode, modifiers: Modifiers) -> Bool {
        switch (key, modifiers) {
        case (.leftArrow, []): keyboardFocus.move(dx: -1, dy: 0)
        case (.rightArrow, []): keyboardFocus.move(dx: 1, dy: 0)
        case (.downArrow, []): keyboardFocus.move(dx: 0, dy: 1)
        case (.upArrow, []): keyboardFocus.move(dx: 0, dy: -1)
        case (.home, []), (.upArrow, .command): keyboardFocus.jump(to: .first)
        case (.end, []), (.downArrow, .command): keyboardFocus.jump(to: .last)
        default: return false
        }
        return true
    }

    /// Reads the highlighted item to VoiceOver, which can't see a highlight that is only drawn.
    func announceHighlight(openingWith barName: String? = nil) {
        guard voiceOver.isRunning() else { return }
        let itemName = keyboardFocus.focusedID.flatMap { (contentView as? ThawBarHostingView)?.itemName(for: $0) }
        let message = [barName, itemName].compactMap(\.self).joined(separator: ". ")
        guard !message.isEmpty else { return }
        voiceOver.announce(message)
    }
}
