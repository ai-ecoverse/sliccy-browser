import Foundation

extension BrowserStore {
    /// Puts open tabs in a new folder, or a new group when `isGroup`, and
    /// answers its identity, or nil when the core refused it.
    @discardableResult
    func createTabFolder(_ tabs: [UUID], in spaceID: UUID, isGroup: Bool = false) -> UUID? {
        guard !isDeleting(spaceID), !tabs.isEmpty else { return nil }
        let id = UUID()
        let creation = CreateFolder(
            workspaceID: family.workspaceID, spaceID: spaceID, folderID: id, placement: .current,
            parentID: nil, title: isGroup ? Self.newGroupTitle : Self.newFolderTitle, color: BrandColor.folderDefault,
            symbol: FolderState.defaultSymbol, tabIDs: tabs, leavesSplits: false, isGroup: isGroup)
        guard family.send(creation, from: self) else { return nil }
        return spaceModel(spaceID)?.folders.contains(id) == true ? id : nil
    }
}
