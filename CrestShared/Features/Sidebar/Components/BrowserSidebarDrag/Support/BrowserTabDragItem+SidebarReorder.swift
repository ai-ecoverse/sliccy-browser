import Foundation

extension BrowserTabDragItem: BrowserSidebarDraggedItem {
    // MARK: - Variables

    var rowID: BrowserSidebarReorderItemID { .tab(tabID) }

    /// Lifting a tab's row alone picks the tab.
    var rowPicks: (tabIDs: [UUID], folderIDs: [UUID]) { ([tabID], []) }

    var firstSelectionID: BrowserSelectionItemID? { .tab(tabID) }

    var carried: CarriedItem { .carriedTab(CarriedTab(tabID: tabID)) }

    var showsFolderNestOutline: Bool { false }

    // MARK: - Actions - Lifting

    func selecting(_ request: BrowserCapturedSelection?) -> BrowserSidebarReorderItem {
        var item = self
        item.selection = request
        return .tab(item)
    }

    func rowSelection(from selected: SelectedTabs) -> TabSelection? {
        selected.selection
    }

    @MainActor
    func stands(
        in space: SpaceModel, section: BrowserSidebarReorderSection, parentItemID: BrowserSidebarReorderItemID?
    ) -> Bool {
        guard let tab = space.shownTab(tabID),
            space.shownSplit(containing: tab.id).map(BrowserSidebarReorderItemID.splitGroup) == parentItemID
        else { return false }
        return section == .tabs(placement: tab.placement, folderID: tab.folderID)
    }
}
