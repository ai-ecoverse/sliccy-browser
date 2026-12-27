import Foundation

/// What a sidebar that picks by tapping has picked: each press, each drag down
/// the circles and All, as the window's selection takes them.
///
/// A picked folder is picked with everything in it, so every row inside shows
/// itself picked, and letting go of one of them lets go of the folder and
/// keeps the rest. A group, or a folder of the open tabs, is its tabs, so
/// picking the last of them picks it too. A saved folder is a thing of its own,
/// and is picked only as itself.
@MainActor
enum BrowserSidebarPicks {
    // MARK: - Actions - Picking

    /// Starts picking in the Space the window shows, with `item` picked, or
    /// picks it too while the window already picks.
    static func begin(with item: BrowserSelectionItemID? = nil, in browser: BrowserStore) {
        let selection = browser.tabMultiSelection
        selection.beginPicking()
        guard let item, let space = browser.shownSpace else { return }
        selection.pick(adding(whole(item, in: space), to: selection.selectedItems, in: space), at: item)
    }

    /// Picks `item`, or lets go of it once it is all picked.
    static func press(_ item: BrowserSelectionItemID, in context: BrowserSidebarListContext) {
        guard context.isPicking, context.isCurrentAndUnlocked else { return }
        let space = context.space
        let selection = context.browser.tabMultiSelection
        let picked = selection.selectedItems
        let whole = whole(item, in: space)
        selection.pick(
            whole.isSubset(of: picked)
                ? removing(whole, from: picked, in: space) : adding(whole, to: picked, in: space), at: item)
    }

    /// Picks every row from the one picked last to `item`, as the sidebar
    /// lists them, or `item` alone when none was picked yet.
    static func pickRange(to item: BrowserSelectionItemID, in browser: BrowserStore) {
        let selection = browser.tabMultiSelection
        guard selection.isPicking, let space = browser.shownSpace else { return }
        let units = BrowserSidebarSelection.itemUnits(in: browser)
        guard let end = units.firstIndex(where: { $0.contains(item) }) else { return }
        let start = selection.anchorItem.flatMap { anchor in units.firstIndex { $0.contains(anchor) } } ?? end
        let run = whole(units[min(start, end)...max(start, end)].joined(), in: space)
        selection.pick(adding(run, to: selection.selectedItems, in: space))
    }

    /// Takes `items`, as the rows a drag moved, as all the window has picked.
    static func take(_ items: [BrowserSelectionItemID], in browser: BrowserStore) {
        guard let space = browser.shownSpace else { return }
        browser.tabMultiSelection.pick(adding(whole(items, in: space), to: [], in: space))
    }

    /// Keeps what is picked to `units`, the rows the list still has, and picked
    /// folders to all they hold, since what is done to one takes a tab that
    /// came into it later too.
    static func reconcile(units: [[BrowserSelectionItemID]], in context: BrowserSidebarListContext) {
        let selection = context.browser.tabMultiSelection
        selection.reconcile(units: units)
        selection.pick(selection.selectedItems.union(whole(selection.selectedItems, in: context.space)))
    }

    // MARK: - Actions - Open Tabs

    /// Whether every open tab of the Space is picked. Reading it observes the
    /// open tabs and what is picked.
    static func openTabsArePicked(in context: BrowserSidebarListContext) -> Bool {
        let openTabs = openTabs(of: context.space)
        return !openTabs.isEmpty && openTabs.isSubset(of: context.browser.tabMultiSelection.selectedItems)
    }

    /// Picks every open tab beside what is picked, or lets go of every pick
    /// once they all are.
    static func toggleOpenTabs(in context: BrowserSidebarListContext) {
        guard context.isPicking, context.isCurrentAndUnlocked else { return }
        let selection = context.browser.tabMultiSelection
        selection.pick(
            openTabsArePicked(in: context)
                ? [] : adding(openTabs(of: context.space), to: selection.selectedItems, in: context.space))
    }

    // MARK: - Actions - Bar

    /// The title of the picks, and the rows that act on them, as the core
    /// answers them. The answer is a value, so reading it observes the
    /// session, the picks and the pages it was made from.
    static func bar(in context: BrowserSidebarListContext) -> SelectionBarAnswer? {
        let browser = context.browser
        _ = browser.sessionRevision
        _ = browser.windowModel?.pinnedRoom
        _ = context.pageAccess.residencyRevision()
        let picked = browser.tabMultiSelection.selectedItems
        return try? browser.core.query(
            SelectionBar(
                workspaceID: browser.family.workspaceID, windowID: browser.windowID, spaceID: context.space.id,
                tabIDs: picked.compactMap(\.tabID), folderIDs: picked.compactMap(\.folderID)))
    }

    // MARK: - Actions - Sets

    /// Everything picking `item` picks: a tab with the rest of its split, or a
    /// folder with all it holds.
    static func whole(_ item: BrowserSelectionItemID, in space: SpaceModel) -> Set<BrowserSelectionItemID> {
        if let folderID = item.folderID {
            guard space.folders.contains(folderID) else { return [] }
            let folders = [folderID] + space.folderChoices(inside: folderID).map(\.id)
            return Set(folders.map(BrowserSelectionItemID.folder)).union(tabs(of: folderID, in: space))
        }
        guard let tabID = item.tabID, space.shownTab(tabID) != nil else { return [] }
        guard let groupID = space.shownSplit(containing: tabID) else { return [item] }
        return Set(space.splitMembers(of: groupID).map { .tab($0.id) })
    }

    static func whole(
        _ items: some Sequence<BrowserSelectionItemID>, in space: SpaceModel
    ) -> Set<BrowserSelectionItemID> {
        items.reduce(into: []) { $0.formUnion(whole($1, in: space)) }
    }

    /// `picked` with `items` too, and with every group and open folder whose
    /// last tab they pick.
    static func adding(
        _ items: Set<BrowserSelectionItemID>, to picked: Set<BrowserSelectionItemID>, in space: SpaceModel
    ) -> Set<BrowserSelectionItemID> {
        var result = picked.union(items)
        for folder in space.folders.models where folder.location == .current {
            let tabs = tabs(of: folder.id, in: space)
            if !tabs.isEmpty, tabs.isSubset(of: result) { result.insert(.folder(folder.id)) }
        }
        return result
    }

    /// `picked` without `items`, and without any folder around one of them,
    /// which is no longer picked whole.
    static func removing(
        _ items: Set<BrowserSelectionItemID>, from picked: Set<BrowserSelectionItemID>, in space: SpaceModel
    ) -> Set<BrowserSelectionItemID> {
        let around = items.flatMap { BrowserSidebarSelection.folders(around: $0, in: space) }
        return picked.subtracting(items).subtracting(around.map { .folder($0.id) })
    }

    private static func tabs(of folderID: UUID, in space: SpaceModel) -> Set<BrowserSelectionItemID> {
        Set(space.tabIDs(inFolder: folderID).map(BrowserSelectionItemID.tab))
    }

    private static func openTabs(of space: SpaceModel) -> Set<BrowserSelectionItemID> {
        space.sidebar.section(.current).rows.reduce(into: []) { result, row in
            if row.kind.opensList {
                result.formUnion(tabs(of: row.id, in: space))
            } else {
                result.formUnion(row.members.map(BrowserSelectionItemID.tab))
            }
        }
    }
}

/// One drag down the circles: it picks every row from the one it began on to
/// the one under the finger, or lets go of them when that first row was picked
/// already. Rows the finger leaves again go back to what they were.
@MainActor
struct BrowserSidebarPickSweep {
    // MARK: - Variables

    private let context: BrowserSidebarListContext
    /// The rows as they stood when the drag began, in the order the sidebar
    /// lists them, with the rows inside closed folders.
    private let units: [[BrowserSelectionItemID]]
    private let start: Int
    private let base: Set<BrowserSelectionItemID>
    private let adds: Bool

    // MARK: - Initializers

    /// A drag that began on `item`, or nil when the list has no such row or
    /// does not pick.
    init?(from item: BrowserSelectionItemID, in context: BrowserSidebarListContext) {
        guard context.isPicking, context.isCurrentAndUnlocked else { return nil }
        let units = BrowserSidebarSelection.itemUnits(in: context.browser)
        guard let start = units.firstIndex(where: { $0.contains(item) }) else { return nil }
        self.context = context
        self.units = units
        self.start = start
        base = context.browser.tabMultiSelection.selectedItems
        adds = !BrowserSidebarPicks.whole(item, in: context.space).isSubset(of: base)
    }

    // MARK: - Actions - Picking

    /// Picks as far as `item`. A row the list no longer has changes nothing.
    func reach(_ item: BrowserSelectionItemID) {
        guard context.isPicking, let end = units.firstIndex(where: { $0.contains(item) }) else { return }
        let space = context.space
        let run = BrowserSidebarPicks.whole(units[min(start, end)...max(start, end)].joined(), in: space)
        context.browser.tabMultiSelection.pick(
            adds
                ? BrowserSidebarPicks.adding(run, to: base, in: space)
                : BrowserSidebarPicks.removing(run, from: base, in: space))
    }
}
