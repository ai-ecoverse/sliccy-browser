import Foundation

extension BrowserFolderDragItem: BrowserSidebarDraggedItem {
    // MARK: - Variables

    var rowID: BrowserSidebarReorderItemID { .folder(folderID) }

    /// Lifting a folder's row alone picks the folder with all it holds.
    var rowPicks: (tabIDs: [UUID], folderIDs: [UUID]) { ([], [folderID]) }

    var firstSelectionID: BrowserSelectionItemID? { .folder(folderID) }

    var carried: CarriedItem { .carriedFolder(CarriedFolder(folderID: folderID)) }

    /// A folder filed inside another changes the structure rather than the
    /// contents, and an outline says "inside this one" where a row highlight
    /// would only say "one of these".
    var showsFolderNestOutline: Bool { true }

    // MARK: - Actions - Lifting

    func selecting(_ request: BrowserCapturedSelection?) -> BrowserSidebarReorderItem {
        var item = self
        item.selection = request
        return .folder(item)
    }

    func rowSelection(from selected: SelectedTabs) -> TabSelection? {
        selected.selection
    }

    @MainActor
    func stands(
        in space: SpaceModel, section: BrowserSidebarReorderSection, parentItemID: BrowserSidebarReorderItemID?
    ) -> Bool {
        space.folders.model(folderID)?.reorderSection == section
    }
}
