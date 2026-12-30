import Foundation

/// Shared drag state and the collaborators authorized to commit its result.
@MainActor
struct BrowserSidebarReorderContext {
    // MARK: - Variables

    let state: BrowserSidebarReorderState
    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController

    // MARK: - Initializers

    init(browser: BrowserStore, spaceAccess: BrowserSpaceAccessController, state: BrowserSidebarReorderState) {
        self.state = state
        self.browser = browser
        self.spaceAccess = spaceAccess
    }

    // MARK: - Actions - Lifting

    /// What lifting `item` carries, as the core reads a sidebar selection, and
    /// where the core would let it land, asked once as the lift begins: the
    /// window's selection when the item carries one, and otherwise the row
    /// alone — a tab, every member of a split, or a folder with all it holds.
    func prepare(
        _ item: BrowserSidebarReorderItem, carrying picks: [BrowserSelectionItemID]? = nil
    ) -> PreparedSidebarLift? {
        let assignment = item.spaceAssignment
        let roots = picks.map { ($0.compactMap(\.tabID), $0.compactMap(\.folderID)) } ?? item.rowPicks
        return try? browser.core.query(
            PrepareSidebarLift(
                workspaceID: browser.family.workspaceID, windowID: browser.windowID, spaceID: assignment.spaceID,
                pressedRowID: item.id.rowID, tabIDs: roots.0, folderIDs: roots.1))
    }

    func plan(for item: BrowserSidebarReorderItem) -> BrowserSidebarLiftPlan? {
        guard let prepared = prepare(item) else { return nil }
        return plan(for: item, prepared: prepared)
    }

    func plan(for item: BrowserSidebarReorderItem, prepared: PreparedSidebarLift) -> BrowserSidebarLiftPlan? {
        guard let selection = item.selection?.selection ?? item.rowSelection(from: prepared.picks) else { return nil }
        return BrowserSidebarLiftPlan(
            selection: selection, targets: prepared.targets,
            selectionRevision: browser.tabMultiSelection.interactionRevision, browser: browser)
    }

    /// What pulling `item`'s row in `section` lifts: the row alone, or the
    /// window's selection when it holds the row, as the core previews it. A
    /// selection lifts as the split or folder around the row when one of its
    /// picks is the split `parentItemID` names or holds the row. Pinned tabs a
    /// selection would carry with others are let go first; nil when that
    /// leaves the row behind.
    func lifting(
        _ item: BrowserSidebarReorderItem, from section: BrowserSidebarReorderSection,
        parentItemID: BrowserSidebarReorderItemID?
    ) -> (BrowserSidebarReorderItem, BrowserSidebarReorderSection, BrowserSidebarLiftPlan)? {
        let firstID = item.firstSelectionID
        let picks = firstID.flatMap { BrowserSidebarSelection.picks(for: $0, in: browser) }
        guard let prepared = prepare(item, carrying: picks) else { return nil }
        if !prepared.releasedPinIDs.isEmpty {
            browser.tabMultiSelection.releasePinnedTabs(
                prepared.releasedPinIDs, keeping: prepared.picks.members.map(\.id),
                units: BrowserSidebarSelection.itemUnits(in: browser))
            if prepared.releasedPinIDs.contains(item.id.rowID) { return nil }
        }
        guard picks != nil, let firstID else {
            return plan(for: item, prepared: prepared).map { (item, section, $0) }
        }
        guard !prepared.picks.roots.isEmpty else { return nil }
        let captured = BrowserCapturedSelection(assignment: item.spaceAssignment, selected: prepared.picks)
        guard let space = browser.spaceModel(item.spaceAssignment.spaceID) else { return nil }
        var lifted = item.selecting(captured)
        var liftedSection = section
        if let parentItemID, case .splitGroup(let groupID) = parentItemID, lifted.selectionRowIDs.contains(parentItemID)
        {
            lifted = .splitGroup(
                BrowserSplitGroupDragItem(
                    groupID: groupID, spaceID: space.id, profileID: space.profileID,
                    memberTabIDs: space.splitMembers(of: groupID).map(\.id), selection: captured))
        }
        if !lifted.selectionRowIDs.contains(item.id),
            let root = captured.rootItems.compactMap(\.folderID).first(where: { root in
                let holds = Set(space.folderChoices(inside: root).map(\.id)).union([root])
                if let folder = firstID.folderID { return holds.contains(folder) }
                return space.tabIDs(inFolder: root).contains { $0 == firstID.tabID }
            }), let folder = space.folders.model(root)
        {
            lifted = .folder(
                BrowserFolderDragItem(
                    folderID: root, spaceID: space.id, profileID: space.profileID, selection: captured))
            liftedSection = folder.reorderSection
        }
        return plan(for: lifted, prepared: prepared).map { (lifted, liftedSection, $0) }
    }

    // MARK: - Actions - Dropping

    /// Commits a released lift as the core's drop intent for where it landed.
    @discardableResult
    func commit(_ drop: BrowserSidebarReorderDrop) -> BrowserSidebarDropReceipt? {
        BrowserSidebarDropCommit(browser: browser).commit(drop)
    }

    /// Shakes the pinned tabs that have no room for the lift released over
    /// them, which the core refused as it aimed there.
    func shakeFullPins() {
        guard let landing = state.picture.resolvedTarget?.insertion else { return }
        browser.shakePins(refusing: state.picture.carry?.refusal, in: browser.spaceModel(landing.spaceID))
    }
}
