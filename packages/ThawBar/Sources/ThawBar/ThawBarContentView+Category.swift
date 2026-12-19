//
//  ThawBarContentView+Category.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

extension ThawBarContentView {
    /// Active category metadata when the bar is presenting a menu bar category.
    var activeCategory: ThawBarCategoryPresentation? {
        presentationState.category
    }

    /// Maximum height available for category list/bar body below the category header.
    var maxCategoryBodyHeight: CGFloat {
        let headerSpace = ThawBarCategoryMetrics.headerHeight + ThawBarCategoryMetrics.dividerHeight
        return max(maxContentHeight - headerSpace, ThawBarCategoryMetrics.emptyRowHeight)
    }

    /// Clip shape used for the chrome: continuous card corners for categories,
    /// classic configurable roundness for section and folder bars.
    var resolvedClipShape: ThawBarBorderShape {
        if activeCategory != nil {
            return ThawBarBorderShape(
                cornerRadius: ThawRadius.panel,
                cornerStyle: .continuous,
                omitTopEdge: false
            )
        }
        return ThawBarBorderShape.thawBarClip(height: contentHeight, roundness: outline.cornerRoundness)
    }

    /// Border shape matching resolvedClipShape.
    func resolvedBorderShape(borderWidth: CGFloat) -> ThawBarBorderShape {
        if activeCategory != nil {
            return resolvedClipShape.inset(by: borderWidth / 2)
        }
        return ThawBarBorderShape.thawBarBorder(
            height: contentHeight,
            roundness: outline.cornerRoundness,
            borderWidth: borderWidth
        )
    }

    /// Keyboard navigation arrangement for the active presentation mode.
    var resolvedKeyboardArrangement: ThawBarKeyboardFocus.Arrangement {
        if let activeCategory, activeCategory.popupStyle == .list {
            return .column
        }
        return switch layout {
        case .horizontal: .row
        case .vertical: .column
        case .grid: .grid(columns: gridColumns)
        }
    }

    /// Directional crossfade transition for switching between categories cleanly.
    func categoryContentTransition(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else {
            return .opacity
        }
        let sign = presentationState.switchDirection.incomingSign
        guard sign != 0 else {
            return .opacity.combined(with: .scale(scale: 0.985))
        }
        let distance: CGFloat = 14
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: sign * distance)),
            removal: .opacity.combined(with: .offset(x: -sign * distance))
        )
    }

    /// Renders the category header plus either the vertical list or the icon bar,
    /// with smooth directional transitions between categories and mode toggles.
    @ViewBuilder
    func categoryChromeContent(
        _ category: ThawBarCategoryPresentation,
        items: [MenuBarItem],
        reduceMotion: Bool
    ) -> some View {
        VStack(spacing: 0) {
            ThawBarCategoryHeaderView(presentation: category, itemCount: items.count)
            Divider()
                .opacity(0.45)
            ZStack(alignment: .top) {
                categoryBody(category, items: items)
                    .id("\(category.id)-\(category.popupStyle.rawValue)")
                    .transition(categoryContentTransition(reduceMotion: reduceMotion))
            }
            .clipped()
        }
        .thawAnimation(ThawMotion.settle, value: category.id, reduced: .fade)
        .thawAnimation(ThawMotion.settle, value: category.popupStyle, reduced: .fade)
    }

    @ViewBuilder
    private func categoryBody(_ category: ThawBarCategoryPresentation, items: [MenuBarItem]) -> some View {
        if items.isEmpty {
            categoryEmptyContent(category, items: items)
        } else {
            switch category.popupStyle {
            case .list:
                ThawBarCategoryListView(
                    source: source,
                    host: host,
                    panel: panel,
                    items: items,
                    images: resolvedImages(items: items),
                    section: section,
                    displayID: screen.thawBarDisplayID,
                    keyboardFocus: keyboardFocus,
                    focusSpace: focusSpace,
                    maxBodyHeight: maxCategoryBodyHeight
                )
            case .iconBar:
                categoryIconBarContent(items: items)
            }
        }
    }

    @ViewBuilder
    private func categoryEmptyContent(_ category: ThawBarCategoryPresentation, items: [MenuBarItem]) -> some View {
        let width: CGFloat = category.popupStyle == .list
            ? ThawBarCategoryMetrics.listWidth
            : ThawBarCategoryMetrics.iconBarMinimumWidth
        Group {
            if let emptyState = source.emptyState, source.hasFoundItems {
                VStack(spacing: ThawSpacing.tight) {
                    Text(emptyState.message)
                        .font(ThawType.footnote)
                        .foregroundStyle(.secondary)
                    if let action = emptyState.action {
                        categoryActionLink(action)
                    }
                }
                .padding(.horizontal, ThawSpacing.row)
                .padding(.vertical, ThawSpacing.base)
            } else if let emptyState = source.emptyState {
                emptyRow(emptyState, items: items)
            } else {
                Text("No items in this category yet.")
                    .font(ThawType.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, ThawSpacing.row)
            }
        }
        .frame(minWidth: width, minHeight: ThawBarCategoryMetrics.emptyRowHeight)
    }

    private func categoryActionLink(_ action: ThawBarAction) -> some View {
        Button {
            panel?.close()
            action.perform()
        } label: {
            Text(action.title)
                .font(ThawType.footnote)
                .underline()
                .padding(.horizontal, ThawSpacing.tight)
                .padding(.vertical, ThawSpacing.hairline)
        }
        .buttonStyle(.plain)
        .thawRowHover()
    }

    @ViewBuilder
    private func categoryIconBarContent(items: [MenuBarItem]) -> some View {
        Group {
            if layout == .horizontal {
                arrangedItems(items)
                    .frame(minWidth: ThawBarCategoryMetrics.iconBarMinimumWidth, minHeight: contentHeight, maxHeight: contentHeight)
            } else {
                arrangedItems(items)
                    .frame(
                        minWidth: ThawBarCategoryMetrics.iconBarMinimumWidth,
                        minHeight: min(totalContentHeight(items: items), maxCategoryBodyHeight),
                        maxHeight: min(totalContentHeight(items: items), maxCategoryBodyHeight)
                    )
            }
        }
        .padding(.horizontal, ThawSpacing.base)
        .padding(.vertical, ThawSpacing.tight)
    }
}
