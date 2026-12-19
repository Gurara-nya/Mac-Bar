//
//  LayoutItemCategoryRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Category picker shown inside the Layout window's single-item inspector once categories exist.
struct LayoutItemCategoryRow: View {
    @Environment(AppState.self) private var appState
    let item: MenuBarItem

    private var manager: MenuBarCategoryManager {
        appState.categoryManager
    }

    var body: some View {
        if manager.hasAssignableCategories, MenuBarCategory.isCategorizable(item) {
            let currentID = manager.categorySet.category(containing: item.uniqueIdentifier)?.id
            LabeledContent("Category") {
                Menu(currentLabel(for: currentID)) {
                    ForEach(manager.categorySet.categories) { category in
                        Button {
                            manager.assign([item], to: .custom(category.id))
                        } label: {
                            if currentID == category.id {
                                Label(category.name, systemImage: "checkmark")
                            } else {
                                Text(category.name)
                            }
                        }
                    }
                    if !manager.categorySet.categories.isEmpty {
                        Divider()
                    }
                    Button {
                        manager.assign([item], to: .other)
                    } label: {
                        let otherLabel = manager.displayName(for: .other)
                        if currentID == nil {
                            Label(otherLabel, systemImage: "checkmark")
                        } else {
                            Text(otherLabel)
                        }
                    }
                }
                .fixedSize()
            }
        }
    }

    private func currentLabel(for currentID: UUID?) -> String {
        if let currentID, let category = manager.categorySet.category(id: currentID) {
            return category.name
        }
        return manager.displayName(for: .other)
    }
}
