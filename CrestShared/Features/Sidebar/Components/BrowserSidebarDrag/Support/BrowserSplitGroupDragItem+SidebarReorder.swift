import Foundation

extension BrowserSplitGroupDragItem: BrowserSidebarDraggedItem {
    // MARK: - Variables

    var rowID: BrowserSidebarReorderItemID { .splitGroup(groupID) }

    /// Lifting a split's row alone picks every member of the split.
    var rowPicks: (tabIDs: [UUID], folderIDs: [UUID]) { (memberTabIDs, []) }

    /// The first member of the split stands for the row.
    var firstSelectionID: BrowserSelectionItemID? { memberTabIDs.first.map(BrowserSelectionItemID.tab) }

    var carried: CarriedItem { .carriedSplit(CarriedSplit(groupID: groupID, memberTabIDs: memberTabIDs)) }

    /// A split group can never appear here: it moves as one block and refuses
    /// folder zones outright.
    var showsFolderNestOutline: Bool { false }

    // MARK: - Actions - Lifting

    func selecting(_ request: BrowserCapturedSelection?) -> BrowserSidebarReorderItem {
        var item = self
        item.selection = request
        return .splitGroup(item)
    }

    /// A split row lifts the run it stood for; one the Space no longer holds
    /// as that split plans nothing.
    func rowSelection(from selected: SelectedTabs) -> TabSelection? {
        guard selected.members.map(\.id) == memberTabIDs,
            selected.members.allSatisfy({ $0.splitGroupID == groupID })
        else { return nil }
        return selected.selection
    }

    /// A split still stands while it holds the members it stood for.
    @MainActor
    func stands(
        in space: SpaceModel, section: BrowserSidebarReorderSection, parentItemID: BrowserSidebarReorderItemID?
    ) -> Bool {
        let members = space.splitMembers(of: groupID)
        guard let first = members.first, members.map(\.id) == memberTabIDs else { return false }
        return section == .tabs(placement: first.placement, folderID: first.folderID)
    }
}
