//
//  ThawBarEffectsControls.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct ThawBarEffectsControls: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var settings: ThawBarSettings

    var body: some View {
        ThawSection("Item effects") {
            ThawPillPicker("Opening", selection: $settings.effects.opening, options: [
                .init(.slide, title: "Slide"),
                .init(.fade, title: "Fade"),
                .init(.instant, title: "Instant"),
            ])
            .settingsSearchAnchor("thawBar.effects")

            ThawPillPicker("Item motion", selection: $settings.effects.motion, options: [
                .init(.quick, title: "Quick"),
                .init(.smooth, title: "Smooth"),
                .init(.spring, title: "Spring"),
                .init(.off, title: "Off"),
            ])
            if reduceMotion {
                Text("Reduce Motion is on. The bar fades instead of sliding, and icons stay still.")
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
            }
            motionSliders
                .disabled(reduceMotion || settings.effects.motion == .off)

            ThawPillPicker("Highlight", selection: $settings.effects.highlight, options: [
                .init(.fill, title: "Fill"),
                .init(.outline, title: "Outline"),
                .init(.underline, title: "Underline"),
            ])
            colorRow

            Button("Reset Effects") {
                settings.effects = ThawBarEffects()
            }
            .buttonStyle(.settingsGlass)
            .disabled(settings.effects == ThawBarEffects())
        }
        .sliderLabelAlignment()
    }

    @ViewBuilder
    private var motionSliders: some View {
        SliderRow("Item speed", value: $settings.effects.speed, in: ThawBarEffects.speedRange, step: 0.1) { value in
            Text(value, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
        SliderRow("Magnification", value: $settings.effects.magnification, in: ThawBarEffects.magnificationRange, step: 0.01) { value in
            Text(value, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
    }

    private var colorRow: some View {
        LabeledContent("Highlight color") {
            Button("Use Accent Color") {
                settings.effects.tint = nil
            }
            .buttonStyle(.settingsGlass)
            .disabled(settings.effects.tint == nil)

            ColorPicker(
                "Highlight color",
                selection: Binding(
                    get: { settings.effects.tint?.color ?? .accentColor },
                    set: { settings.effects.tint = StoredColor($0) }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
        }
    }
}

/// Sample buttons never click real menu bar items or require screen recording.
struct ThawBarEffectsPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight
    @State private var selected = "wifi"
    @State private var hovered: String?
    @State private var replay = 0
    @State private var visible = true

    let effects: ThawBarEffects

    var body: some View {
        ThawBarPreviewStage(displayID: nil) {
            HStack(spacing: 6) {
                sample("wifi", label: "Wi-Fi")
                sample("headphones", label: "Headphones")
                sample("moon.fill", label: "Focus")
                sample("battery.75", label: "Battery")
                sample("clock", label: "Clock")
            }
            .padding(10)
            .background(.regularMaterial, in: Capsule())
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion || effects.opening != .slide ? 0 : -6)
            .task(id: replay) { await replayOpening() }
            .onChange(of: effects.opening) { replay += 1 }
        }
        HStack {
            Text("Hover over an icon or click it to try the effects.")
                .font(ThawType.detail)
                .foregroundStyle(ThawInk.supporting)
            Spacer()
            Button("Replay Opening") { replay += 1 }
                .buttonStyle(.settingsGlass)
        }
    }

    private func replayOpening() async {
        guard replay > 0 else { return }
        visible = false
        do {
            try await Task.sleep(for: .milliseconds(100))
        } catch { return }
        let slide = !reduceMotion && effects.opening == .slide
        withAnimation(effects.opening == .instant ? nil : .easeOut(duration: slide ? 0.16 : 0.1)) {
            visible = true
        }
    }

    private func sample(_ symbol: String, label: LocalizedStringResource) -> some View {
        let focused = hovered == nil && selected == symbol
        return Button {
            selected = symbol
        } label: {
            Image(systemName: symbol)
                .font(ThawType.sidebarSymbol)
                .frame(width: 40, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(SampleStyle(effects: effects, focused: focused, hovered: hovered == symbol, space: highlight))
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(selected == symbol ? .isSelected : [])
        .onHover { inside in
            if inside {
                hovered = symbol
            } else if hovered == symbol {
                hovered = nil
            }
        }
    }

    private struct SampleStyle: ButtonStyle {
        let effects: ThawBarEffects
        let focused: Bool
        let hovered: Bool
        let space: Namespace.ID

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.modifier(ThawBarItemEffect(
                effects: effects, focused: focused, hovered: hovered, pressed: configuration.isPressed, space: space
            ))
        }
    }
}
