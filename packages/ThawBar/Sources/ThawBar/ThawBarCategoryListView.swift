//
//  ThawBarCategoryListView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

// MARK: - ThawBarCategoryHeaderView

/// Compact top bar for a category popup: symbol, name, item count, and List / Icon Bar toggle.
struct ThawBarCategoryHeaderView: View {
    let presentation: ThawBarCategoryPresentation
    let itemCount: Int

    private var toggleSymbol: String {
        presentation.popupStyle == .list ? "square.grid.2x2" : "list.bullet"
    }

    private var toggleTooltip: String {
        presentation.popupStyle == .list
            ? String(localized: "Switch to Icon Bar")
            : String(localized: "Switch to List View")
    }

    var body: some View {
        HStack(spacing: ThawSpacing.tight) {
            Image(systemName: presentation.symbol)
                .font(ThawType.label)
                .foregroundStyle(presentation.accentColor ?? .primary)
                .frame(width: 16, height: 16)
            Text(verbatim: presentation.title)
                .font(ThawType.label.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: "\(itemCount)")
                .font(ThawType.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer(minLength: ThawSpacing.base)
            if let onToggle = presentation.onTogglePopupStyle {
                Button(action: onToggle) {
                    Image(systemName: toggleSymbol)
                        .font(ThawType.detail)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .thawRowHover()
                .help(toggleTooltip)
                .accessibilityLabel(toggleTooltip)
            }
        }
        .padding(.horizontal, ThawSpacing.row)
        .frame(height: ThawBarCategoryMetrics.headerHeight)
    }
}

// MARK: - ThawBarCategoryMetrics

/// Shared sizing metrics so SwiftUI layout and NSPanel frame morphing agree on exact dimensions.
enum ThawBarCategoryMetrics {
    static let headerHeight: CGFloat = 32
    static let dividerHeight: CGFloat = 1
    static let listWidth: CGFloat = 240
    static let iconBarMinimumWidth: CGFloat = 168
    static let rowHeight: CGFloat = 30
    static let rowSpacing: CGFloat = 2
    static let listVerticalPadding: CGFloat = 6
    static let emptyRowHeight: CGFloat = 46
    static let glyphSlotWidth: CGFloat = 24
    static let glyphFittingHeight: CGFloat = 18

    static func listContentHeight(itemCount: Int, maxBodyHeight: CGFloat) -> CGFloat {
        guard itemCount > 0 else {
            return min(emptyRowHeight, maxBodyHeight)
        }
        let rowsHeight = CGFloat(itemCount) * rowHeight + CGFloat(max(0, itemCount - 1)) * rowSpacing
        let total = rowsHeight + listVerticalPadding * 2
        return min(total, maxBodyHeight)
    }
}

// MARK: - ThawBarCategoryListView

/// Vertical list of menu bar items showing each item's icon and name.
struct ThawBarCategoryListView: View {
    let source: any ThawBarSource
    let host: any ThawBarHost
    weak var panel: ThawBarPanel?
    let items: [MenuBarItem]
    let images: [MenuBarItemTag: MenuBarItemDisplayImage]
    let section: MenuBarSectionName
    let displayID: CGDirectDisplayID
    let keyboardFocus: ThawBarKeyboardFocus
    let focusSpace: Namespace.ID
    let maxBodyHeight: CGFloat

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: ThawBarCategoryMetrics.rowSpacing) {
                    ForEach(Array(items.enumerated()), id: \.element.uniqueIdentifier) { index, item in
                        ThawBarCategoryListRow(
                            source: source,
                            host: host,
                            panel: panel,
                            entry: ThawBarEntry(item: item),
                            section: section,
                            displayID: displayID,
                            tooltipDelay: host.tooltipDelay,
                            displayImage: images[item.tag],
                            isKeyboardFocused: keyboardFocus.focusedID == item.uniqueIdentifier,
                            isHovered: keyboardFocus.hoveredID == item.uniqueIdentifier,
                            focusSpace: focusSpace,
                            activationRequest: keyboardFocus.activationRequest,
                            onHover: { hovering in
                                if hovering {
                                    keyboardFocus.pointerEntered(index)
                                } else {
                                    keyboardFocus.pointerExited(item.uniqueIdentifier)
                                }
                            }
                        )
                        .id(item.uniqueIdentifier)
                    }
                }
                .padding(.horizontal, ThawSpacing.tight)
                .padding(.vertical, ThawBarCategoryMetrics.listVerticalPadding)
            }
            .onChange(of: keyboardFocus.scrollRequest) {
                if let focusedID = keyboardFocus.focusedID {
                    proxy.scrollTo(focusedID)
                }
            }
        }
        .frame(
            width: ThawBarCategoryMetrics.listWidth,
            height: ThawBarCategoryMetrics.listContentHeight(itemCount: items.count, maxBodyHeight: maxBodyHeight)
        )
    }
}

// MARK: - ThawBarCategoryListRow

/// One clickable row in the category popup list: leading menu bar glyph + app/item name.
struct ThawBarCategoryListRow: View {
    let source: any ThawBarSource
    let host: any ThawBarHost
    weak var panel: ThawBarPanel?

    let entry: ThawBarEntry
    let section: MenuBarSectionName
    let displayID: CGDirectDisplayID
    let tooltipDelay: TimeInterval
    let displayImage: MenuBarItemDisplayImage?
    let isKeyboardFocused: Bool
    let isHovered: Bool
    let focusSpace: Namespace.ID
    let activationRequest: ThawBarKeyboardFocus.Activation?
    let onHover: (Bool) -> Void

    @State private var isPressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isHighlighted: Bool {
        isHovered || isKeyboardFocused
    }

    private var itemName: String {
        source.name(for: entry)
    }

    private var leftClickAction: () -> Void {
        clickAction(with: .left)
    }

    private var rightClickAction: () -> Void {
        clickAction(with: .right)
    }

    private var thawMenuProvider: () -> NSMenu? {
        let entry = self.entry
        return { [source] in
            source.menu(for: entry)
        }
    }

    private func clickAction(with button: CGMouseButton) -> () -> Void {
        let entry = self.entry
        let section = self.section
        let displayID = self.displayID
        return { [source, weak host, weak panel] in
            guard let host else { return }
            let panel = panel
            host.hideSection(section, closing: panel)
            Task {
                await panel?.waitUntilClosed(timeout: .milliseconds(200))
                _ = await source.open(entry, with: button, on: displayID)
            }
        }
    }

    private var rowShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ThawRadius.row, style: .continuous)
    }

    @ViewBuilder
    private var rowHighlight: some View {
        let effects = host.effects
        let tint = effects.tint?.color ?? Color.accentColor
        switch effects.highlight {
        case .fill:
            Color.clear.thawGlass(
                .selection(tint, strength: isPressed || isKeyboardFocused ? .selected : .hover),
                in: rowShape
            )
        case .outline:
            rowShape.strokeBorder(tint, lineWidth: isPressed ? 2 : 1.5)
        case .underline:
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Capsule().fill(tint).frame(height: isPressed ? 2.5 : 2)
                    .padding(.horizontal, ThawSpacing.base)
            }
        }
    }

    var body: some View {
        let effects = host.effects
        HStack(spacing: ThawSpacing.base) {
            glyphView
                .frame(width: ThawBarCategoryMetrics.glyphSlotWidth, height: 20, alignment: .center)
            Text(verbatim: itemName)
                .font(ThawType.body)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, ThawSpacing.base)
        .frame(height: ThawBarCategoryMetrics.rowHeight)
        .contentShape(Rectangle())
        .background {
            if isHighlighted, effects.motion != .off, !reduceMotion {
                rowHighlight.matchedGeometryEffect(id: "categoryRowFocus", in: focusSpace)
            } else if isHighlighted || isPressed {
                rowHighlight
            }
        }
        .thawSelectionCue(isSelected: isKeyboardFocused, in: rowShape)
        .thawAnimation(effects.animation(keyboard: isKeyboardFocused), value: isHighlighted)
        .thawAnimation(ThawMotion.instant.speed(effects.boundedSpeed), value: isPressed)
        .onChange(of: activationRequest) { _, request in
            guard let request, request.id == entry.id else { return }
            clickAction(with: request.secondary ? .right : .left)()
        }
        .overlay {
            ThawBarItemClickView(
                item: entry.item,
                name: itemName,
                tooltipDelay: tooltipDelay,
                leftClickAction: leftClickAction,
                rightClickAction: rightClickAction,
                onHover: onHover,
                thawMenuProvider: thawMenuProvider,
                onPress: { isPressed = $0 }
            )
        }
        .accessibilityLabel(itemName)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, leftClickAction)
        .accessibilityAction(named: "Click", leftClickAction)
        .accessibilityAction(named: "Right-click", rightClickAction)
    }

    @ViewBuilder
    private var glyphView: some View {
        if let displayImage {
            let fitted = displayImage.targetSize(
                fittingHeight: ThawBarCategoryMetrics.glyphFittingHeight,
                trimsCapturePadding: true
            )
            let clamped = Self.clampedSize(fitted, maxWidth: ThawBarCategoryMetrics.glyphSlotWidth)
            MenuBarItemGlyph(
                image: displayImage,
                fittingHeight: ThawBarCategoryMetrics.glyphFittingHeight,
                reinksCaptures: true,
                trimsCapturePadding: true,
                drawnSize: clamped
            )
        } else {
            Image(systemName: "app.dashed")
                .font(ThawType.detail)
                .foregroundStyle(.secondary)
        }
    }

    private static func clampedSize(_ size: CGSize, maxWidth: CGFloat) -> CGSize {
        guard size.width > maxWidth, size.width > 0 else { return size }
        let ratio = maxWidth / size.width
        return CGSize(width: maxWidth, height: size.height * ratio)
    }
}
