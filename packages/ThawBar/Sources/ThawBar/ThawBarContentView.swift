//
//  ThawBarContentView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// What the keyboard highlight has to follow: the item order and arrangement.
private struct KeyboardLayoutKey: Equatable {
    let itemIDs: [String]
    let arrangement: ThawBarKeyboardFocus.Arrangement
}

struct ThawBarContentView: View {
    let host: any ThawBarHost
    let presentationState: ThawBarPresentationState
    let keyboardFocus: ThawBarKeyboardFocus
    /// The bar this content is in, closed before an item opens; nil where there is none, as in tests.
    weak var panel: ThawBarPanel?
    @Namespace var focusSpace
    @State var frame = CGRect.zero
    @State var scrollIndicatorsFlashTrigger = 0
    @State var cacheGracePeriodActive = true
    @State var loadingTimedOut = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var source: any ThawBarSource {
        presentationState.source
    }

    var screen: NSScreen {
        presentationState.screen
    }

    var section: MenuBarSectionName {
        presentationState.section
    }

    init(
        host: any ThawBarHost,
        presentationState: ThawBarPresentationState,
        keyboardFocus: ThawBarKeyboardFocus,
        panel: ThawBarPanel?
    ) {
        self.host = host
        self.presentationState = presentationState
        self.keyboardFocus = keyboardFocus
        self.panel = panel
    }

    init(
        host: any ThawBarHost,
        source: any ThawBarSource,
        keyboardFocus: ThawBarKeyboardFocus,
        panel: ThawBarPanel?,
        screen: NSScreen,
        section: MenuBarSectionName
    ) {
        self.init(
            host: host,
            presentationState: ThawBarPresentationState(source: source, screen: screen, section: section),
            keyboardFocus: keyboardFocus,
            panel: panel
        )
    }

    var outline: ThawBarOutline {
        host.outline
    }

    /// The layout and item sizing saved for this bar's display.
    var arrangement: ThawBarArrangement {
        host.arrangement(on: screen.thawBarDisplayID)
    }

    var layout: ThawBarLayout {
        arrangement.layout
    }

    var gridColumns: Int {
        arrangement.gridColumns
    }

    var itemSpacing: CGFloat {
        itemSizing.itemSpacing(points: arrangement.itemSpacing)
    }

    private var horizontalPadding: CGFloat {
        ThawSpacing.base
    }

    private var verticalPadding: CGFloat {
        host.hasNotch(screen) && outline.hasRoundedShape ? 2 : 0
    }

    var contentHeight: CGFloat {
        let menuBarHeight = host.menuBarHeight(on: screen)
        if outline.notchInset > 0, host.hasNotch(screen) {
            return menuBarHeight - outline.notchInset * 2
        }
        return menuBarHeight
    }

    var itemMaxHeight: CGFloat? {
        // Preserve native icon height regardless of shape insets; the clip trims overflow.
        let menuBarHeight = host.menuBarHeight(on: screen)
        return menuBarHeight > 0 ? menuBarHeight : nil
    }

    /// Cap vertical and grid content to keep the panel within the visible screen.
    var maxContentHeight: CGFloat {
        let menuBarHeight = host.menuBarHeight(on: screen)
        let available = (screen.frame.maxY - menuBarHeight) - screen.visibleFrame.minY
        let totalPadding: CGFloat = 10 + verticalPadding * 2
        return max(available - totalPadding, contentHeight)
    }

    func totalContentHeight(items: [MenuBarItem]) -> CGFloat {
        switch layout {
        case .horizontal:
            return contentHeight
        case .vertical:
            return CGFloat(items.count) * itemRowHeight
        case .grid:
            let rowCount = Int(ceil(Double(items.count) / Double(gridColumns)))
            return CGFloat(rowCount) * itemRowHeight
        }
    }

    func itemView(for item: MenuBarItem, image: MenuBarItemDisplayImage?, at index: Int) -> some View {
        ThawBarItemView(
            source: source,
            host: host,
            panel: panel,
            entry: ThawBarEntry(item: item),
            section: section,
            displayID: screen.thawBarDisplayID,
            sizing: itemSizing,
            tooltipDelay: host.tooltipDelay,
            displayImage: image,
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
        .id(item.tag)
    }

    /// Resolve each picture once by tag, shared by layout measurement and drawing.
    func resolvedImages(items: [MenuBarItem]) -> [MenuBarItemTag: MenuBarItemDisplayImage] {
        items.reduce(into: [MenuBarItemTag: MenuBarItemDisplayImage]()) { images, item in
            images[item.tag] = source.picture(for: ThawBarEntry(item: item))
        }
    }

    var body: some View {
        // Pictures are keyed by item tag, so the layout works with the entries' items.
        let items = source.entries(on: screen.thawBarDisplayID).map(\.item)
        let outline = self.outline
        let clipShape = resolvedClipShape
        ZStack {
            // The host's backdrop and ink, clipped here so its own view needn't.
            host.chrome(
                chromeInnerContent(items: items),
                shape: clipShape,
                on: screen
            )
            .clipShape(clipShape)

            if let border = outline.border {
                // Trace the clip; omit the square-corner top edge to avoid the display's rounded-corner clipping.
                resolvedBorderShape(borderWidth: border.width)
                    .stroke(lineWidth: border.width)
                    .foregroundStyle(Color(cgColor: border.color))
            }
        }
        // The 5pt inset is what makes this read as a floating bar.
        .padding(5)
        // The panel supplies the shadow; another here enters its alpha mask and adds a second contour.
        // show() sets it, and this follows a change while the bar is open.
        .onChange(of: outline.castsShadow) { _, castsShadow in
            panel?.hasShadow = castsShadow
            panel?.invalidateShadow()
        }
        .frame(maxWidth: screen.frame.width)
        .fixedSize(horizontal: true, vertical: activeCategory != nil || layout == .horizontal)
        // Keep keyboard focus in range and map arrows to the current layout.
        .onChange(of: KeyboardLayoutKey(itemIDs: items.map(\.uniqueIdentifier), arrangement: resolvedKeyboardArrangement), initial: true) { _, key in
            keyboardFocus.update(itemIDs: key.itemIDs, arrangement: key.arrangement)
        }
        .onAppear {
            Self.diagLog.notice("""
            ThawBarContentView appeared: \
            displayID=\(screen.thawBarDisplayID) \
            backingScaleFactor=\(Double(screen.backingScaleFactor)) \
            hasNotch=\(host.hasNotch(screen)) \
            contentHeight=\(Double(contentHeight)) \
            itemMaxHeight=\(Double(itemMaxHeight ?? 0)) itemScale=\(Double(itemSizing.scale)) \
            menuBarHeight=\(Double(host.menuBarHeight(on: screen))) \
            layout=\(String(describing: layout)) \
            items=\(items.count) \
            section=\(section.logString)
            """)
        }
        .onFrameChange(update: $frame)
        .task(id: section) {
            cacheGracePeriodActive = true
            loadingTimedOut = false
            try? await Task.sleep(for: .milliseconds(600))
            cacheGracePeriodActive = false
            try? await Task.sleep(for: .seconds(2))
            loadingTimedOut = true
        }
    }

    @ViewBuilder
    private func chromeInnerContent(items: [MenuBarItem]) -> some View {
        if let activeCategory {
            categoryChromeContent(activeCategory, items: items, reduceMotion: reduceMotion)
        } else {
            Group {
                if layout == .horizontal {
                    content(items: items).frame(height: contentHeight)
                } else {
                    content(items: items)
                        .frame(height: min(totalContentHeight(items: items), maxContentHeight))
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
        }
    }

    static let diagLog = DiagLog(category: "ThawBar.Content")

    @ViewBuilder
    private func content(items: [MenuBarItem]) -> some View {
        // App-icon fallbacks keep the bar usable with Accessibility alone, without a screen-recording gate.
        if items.isEmpty, let emptyState = source.emptyState {
            emptyRow(emptyState, items: items)
        } else if !source.hasFoundItems {
            notFoundRow
        } else if !source.canShowPictures {
            unableToShowRow(items: items)
        } else {
            arrangedItems(items)
        }
    }
}
