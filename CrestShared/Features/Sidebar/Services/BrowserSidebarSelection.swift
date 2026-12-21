import Foundation

/// The window's sidebar selection over what the sidebar shows: the units a
/// click, a range or Select All takes, in the order the core's outline lists
/// them, and what the selected picks hold, as the core previews it.
@MainActor
enum BrowserSidebarSelection {
    // MARK: - Actions - Units

    /// The items a person can select in the Space the window shows, in the
    /// order the sidebar shows them, each unit what one click selects: a tab,
    /// a folder, or the members of a split. It follows the core's outline:
    /// pinned tabs, the saved section while it is open, then the open tabs;
    /// the inside of an open folder after its row, and the rows a collapsed
    /// folder keeps on screen: the rows of its kept tabs, and the folders on
    /// the way to them. When `sections` is supplied, only those sections'
    /// tab units are included. A locked Space offers none.
    static func itemUnits(in browser: BrowserStore, sections: Set<TabPlacement>? = nil) -> [[BrowserSelectionItemID]] {
        guard let space = browser.spaceModel(browser.selectedSpaceID) else { return [] }
        let interaction = browser.interactionObserver as? BrowserSidebarInteractionState
        if space.settings.accessPolicy == .deviceOwnerAuthentication {
            guard let access = interaction?.sidebarSpaceAccess, !access.isLocked(space) else { return [] }
        }
        var units: [[BrowserSelectionItemID]] = []
        func walk(_ list: SidebarListModel, keeping kept: Set<UUID>? = nil) {
            for item in BrowserSidebarListItem.items(of: list, in: space, keeping: kept) {
                switch item.content {
                case .tab(let tab):
                    units.append([.tab(tab.id)])
                case .split(_, let members):
                    units.append(members.map { .tab($0.id) })
                case .folder(let folder):
                    if sections == nil { units.append([.folder(folder.id)]) }
                    let state = interaction?.collapsedFolderVisibility(
                        for: BrowserFolderRuntimeAssignment(
                            folderID: folder.id, spaceID: space.id, profileID: space.profileID)
                    ).state
                    let showsAll = BrowserFolderGroupConfiguration.showsAllContents(
                        isCollapsed: folder.isCollapsed, inheritedKeptTabIDs: kept,
                        isOpenInClosedFolder: state?.isOpenInClosedFolder == true)
                    let inside = space.sidebar.inside(folder.id)
                    if showsAll {
                        walk(inside)
                    } else {
                        let restricted = kept ?? state?.keptTabIDs ?? []
                        if !restricted.isEmpty { walk(inside, keeping: restricted) }
                    }
                }
            }
        }
        if sections?.contains(.pinned) != false { walk(space.pinSource.sidebar.section(.pinned)) }
        if space.settings.isSavedTabsExpanded, sections?.contains(.saved) != false {
            walk(space.sidebar.section(.saved))
        }
        if sections?.contains(.current) != false { walk(space.sidebar.section(.current)) }
        return units
    }

    /// The same units, of tabs alone.
    static func units(in browser: BrowserStore) -> [[UUID]] {
        itemUnits(in: browser).map { $0.compactMap(\.tabID) }.filter { !$0.isEmpty }
    }

    /// Selects the visible units of the Space that opened the menu.
    static func selectAll(in browser: BrowserStore, spaceID: UUID, sections: Set<TabPlacement>?) {
        guard browser.selectedSpaceID == spaceID else { return }
        browser.tabMultiSelection.selectAll(units: itemUnits(in: browser, sections: sections))
    }

    // MARK: - Actions - Capture

    /// What the selection holds, as the core previews it, when it holds
    /// `item`: the Space the window shows, and the picks the selection holds
    /// in sidebar order. Nil when the selection does not hold the item.
    static func capture(for item: BrowserSelectionItemID, in browser: BrowserStore) -> BrowserCapturedSelection? {
        guard let space = browser.shownSpace, let items = picks(for: item, in: browser) else { return nil }
        return capture(items, in: space, of: browser)
    }

    /// Takes the selected roots in the order the visible projection supplies.
    static func picks(for item: BrowserSelectionItemID, in browser: BrowserStore) -> [BrowserSelectionItemID]? {
        let selection = browser.tabMultiSelection
        guard selection.contains(item) else { return nil }
        let items = itemUnits(in: browser).flatMap { $0 }.filter { selection.selectedItems.contains($0) }
        return items.contains(item) ? items : nil
    }

    /// What `items` of `space` hold there, as the core previews it.
    static func capture(
        _ items: [BrowserSelectionItemID], in space: SpaceModel, of browser: BrowserStore
    ) -> BrowserCapturedSelection? {
        guard
            let selected = try? browser.core.query(
                SelectionPreview(
                    workspaceID: browser.family.workspaceID, spaceID: space.id, tabIDs: items.compactMap(\.tabID),
                    folderIDs: items.compactMap(\.folderID)))
        else { return nil }
        return BrowserCapturedSelection(
            assignment: BrowserSpaceRuntimeAssignment(spaceID: space.id, profileID: space.profileID),
            selected: selected)
    }

    // MARK: - Actions - Showing

    /// Whether a row draws itself selected for tab actions: the window's
    /// selection holds it and no selected folder around it does. Reading it
    /// observes the item's own membership, and the row's folders only while
    /// it is selected.
    static func showsSelected(_ item: BrowserSelectionItemID, in context: BrowserSidebarListContext) -> Bool {
        let selection = context.browser.tabMultiSelection
        guard selection.contains(item) else { return false }
        return !isCoveredBySelectedFolder(item, in: context.space, selection: selection)
    }

    /// Whether a selected folder holds the item, however deep.
    static func isCoveredBySelectedFolder(
        _ item: BrowserSelectionItemID, in space: SpaceModel, selection: BrowserTabMultiSelection
    ) -> Bool {
        guard selection.isEngaged else { return false }
        var parent: UUID? =
            switch item {
            case .tab(let id): space.shownTab(id)?.folderID
            case .folder(let id): space.folders.model(id)?.parentID
            }
        var visited: Set<UUID> = []
        while let id = parent, visited.insert(id).inserted {
            if selection.contains(.folder(id)) { return true }
            parent = space.folders.model(id)?.parentID
        }
        return false
    }
}
