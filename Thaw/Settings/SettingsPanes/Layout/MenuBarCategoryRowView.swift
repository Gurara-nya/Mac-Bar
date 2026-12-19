//
//  MenuBarCategoryRowView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

extension MenuBarCategoryTriggerStyle {
    var localizedLabel: LocalizedStringKey {
        switch self {
        case .iconAndText: "Icon & Text"
        case .textOnly: "Text Only"
        case .iconOnly: "Icon Only"
        }
    }
}

extension MenuBarCategoryPopupStyle {
    var localizedLabel: LocalizedStringKey {
        switch self {
        case .list: "List (Icon & Name)"
        case .iconBar: "Icon Bar"
        }
    }
}

// MARK: - MenuBarCategoryRowView

/// Settings editor row for one custom menu bar category: rename, reorder,
/// menu bar appearance, popup layout override, and app membership management.
struct MenuBarCategoryRowView: View {
    @Environment(AppState.self) private var appState
    let category: MenuBarCategory
    let index: Int
    let totalCount: Int
    let liveItemsByID: [String: MenuBarItem]
    let assignableItems: [MenuBarItem]

    @State private var draftName: String

    init(
        category: MenuBarCategory,
        index: Int,
        totalCount: Int,
        liveItemsByID: [String: MenuBarItem],
        assignableItems: [MenuBarItem]
    ) {
        self.category = category
        self.index = index
        self.totalCount = totalCount
        self.liveItemsByID = liveItemsByID
        self.assignableItems = assignableItems
        _draftName = State(initialValue: category.name)
    }

    private var manager: MenuBarCategoryManager {
        appState.categoryManager
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            headerRow
            MenuBarCategoryStyleControls(
                triggerStyle: Binding(
                    get: { category.triggerStyle },
                    set: { manager.updateStyle(id: category.id, triggerStyle: $0) }
                ),
                symbol: Binding(
                    get: { category.symbol },
                    set: { manager.updateStyle(id: category.id, symbol: $0) }
                ),
                colorHex: Binding(
                    get: { category.colorHex },
                    set: { manager.updateStyle(id: category.id, colorHex: .some($0)) }
                ),
                popupStyle: Binding(
                    get: { category.popupStyle },
                    set: { manager.updateStyle(id: category.id, popupStyle: .some($0)) }
                )
            )
            membersSection
        }
        .padding(.vertical, ThawSpacing.tight)
        .onChange(of: category.name) { _, updated in
            if draftName != updated {
                draftName = updated
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: ThawSpacing.tight) {
            TextField("Category name", text: $draftName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { commitName() }

            Spacer(minLength: ThawSpacing.base)

            Button {
                manager.moveCategory(from: index, to: index - 1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.settingsGlass)
            .disabled(index == 0)
            .help("Move category left in the menu bar")
            .accessibilityLabel("Move \(category.name) earlier")

            Button {
                manager.moveCategory(from: index, to: index + 1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.settingsGlass)
            .disabled(index + 1 >= totalCount)
            .help("Move category right in the menu bar")
            .accessibilityLabel("Move \(category.name) later")

            Button(role: .destructive) {
                manager.deleteCategory(id: category.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.settingsGlass)
            .help("Delete category")
            .accessibilityLabel("Delete \(category.name)")
        }
    }

    private var membersSection: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.tight) {
            ForEach(category.memberIdentifiers, id: \.self) { identifier in
                memberRow(identifier)
            }
            addAppMenu
                .padding(.leading, ThawSpacing.inset)
        }
    }

    private func memberRow(_ identifier: String) -> some View {
        let item = liveItemsByID[identifier]
        let name = item.map(MenuBarItemDisplayName.displayName(for:)) ?? identifier
        return HStack(spacing: ThawSpacing.base) {
            Text(name)
                .font(ThawType.detail)
                .foregroundStyle(item == nil ? .secondary : .primary)
            if item == nil {
                ThawBadge("not running")
            }
            Spacer()
            Button {
                manager.removeMemberIdentifier(identifier)
            } label: {
                Image(systemName: "minus.circle")
                    .hoverWashIcon()
            }
            .buttonStyle(.plain)
            .help("Remove from category")
            .accessibilityLabel("Remove \(name) from \(category.name)")
        }
        .padding(.leading, ThawSpacing.inset)
    }

    private var addAppMenu: some View {
        let candidates = assignableItems.filter { !category.contains($0.uniqueIdentifier) }
        return Menu {
            if candidates.isEmpty {
                Text("No other running items available")
            } else {
                ForEach(candidates, id: \.uniqueIdentifier) { item in
                    Button(MenuBarItemDisplayName.displayName(for: item)) {
                        manager.assign([item], to: .custom(category.id))
                    }
                }
            }
        } label: {
            Label("Add App…", systemImage: "plus")
                .font(ThawType.detail)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(candidates.isEmpty)
    }

    private func commitName() {
        manager.rename(id: category.id, to: draftName)
    }
}

// MARK: - MenuBarCategoryStyleControls

/// Shared style controls for both custom categories and the automatic Other category.
struct MenuBarCategoryStyleControls: View {
    @Binding var triggerStyle: MenuBarCategoryTriggerStyle
    @Binding var symbol: String
    @Binding var colorHex: String?
    @Binding var popupStyle: MenuBarCategoryPopupStyle?

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.tight) {
            HStack(spacing: ThawSpacing.base) {
                Text("Menu bar")
                    .font(ThawType.detail)
                    .foregroundStyle(.secondary)
                Picker("Menu bar style", selection: $triggerStyle) {
                    ForEach(MenuBarCategoryTriggerStyle.allCases) { style in
                        Text(style.localizedLabel).tag(style)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()

                if triggerStyle != .textOnly {
                    symbolPicker
                }

                Toggle("Color", isOn: Binding(
                    get: { colorHex != nil },
                    set: { isOn in colorHex = isOn ? "#007AFF" : nil }
                ))
                if let hex = colorHex, let color = CategoryColorHex.swiftUIColor(from: hex) {
                    ColorPicker(
                        "Category color",
                        selection: Binding(
                            get: { color },
                            set: { colorHex = CategoryColorHex.hexString(from: NSColor($0)) }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: ThawSpacing.base) {
                Text("Popup view")
                    .font(ThawType.detail)
                    .foregroundStyle(.secondary)
                Picker("Popup view", selection: $popupStyle) {
                    Text("Default").tag(MenuBarCategoryPopupStyle?.none)
                    ForEach(MenuBarCategoryPopupStyle.allCases) { style in
                        Text(style.localizedLabel).tag(Optional(style))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, ThawSpacing.inset)
    }

    private var symbolPicker: some View {
        Picker("Category icon", selection: $symbol) {
            ForEach(MenuBarCategory.symbols, id: \.self) { name in
                Label {
                    Text(verbatim: name)
                } icon: {
                    Image(systemName: name)
                }
                .labelStyle(.iconOnly)
                .tag(name)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
    }
}
