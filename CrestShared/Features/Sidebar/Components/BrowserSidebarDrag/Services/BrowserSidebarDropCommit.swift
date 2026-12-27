import Foundation

// MARK: - Types

/// The rows the accepted drop produced in the sidebar.
struct BrowserSidebarDropReceipt {
    let assignment: BrowserSpaceRuntimeAssignment
    let rows: Set<BrowserSidebarReorderItemID>
}

/// Commits a sidebar drop as the core's drop intent for where the core lands
/// it. Which edit a drop makes, and every rule that refuses it, is the
/// core's, locked and departing Spaces included: this only hands over where
/// the lift landed, and shows the person a refusal's own words.
@MainActor
struct BrowserSidebarDropCommit {
    // MARK: - Variables

    let browser: BrowserStore

    // MARK: - Actions - Committing

    /// Commits `drop` where the core lands it, and resolves the accepted
    /// rows from the core's updated read model.
    @discardableResult
    func commit(_ drop: BrowserSidebarReorderDrop) -> BrowserSidebarDropReceipt? {
        let (item, place, plan) = (drop.item, drop.place, drop.plan)
        // The lift names its Space by profile too; a Space replaced under it
        // is not the one it was lifted from.
        let assignment = item.spaceAssignment
        guard let space = browser.spaceModel(assignment.spaceID), space.profileID == assignment.profileID
        else { return nil }
        // Another Space's list takes the lift only while the window lays it
        // out beside the lift's own.
        let receiving = place.receivingSpaceID.flatMap { browser.spaceModel($0) }
        if let id = place.receivingSpaceID, receiving == nil || !browser.presentsSpace(id) { return nil }
        let destination = place.followedSpaceID.flatMap { browser.spaceModel($0) }
        if place.followedSpaceID != nil, destination == nil { return nil }
        let intent = PlaceSidebarLift(
            workspaceID: browser.family.workspaceID, windowID: browser.windowID, spaceID: space.id,
            selection: plan.selection, destination: place)
        let sources = BrowserTabCopySources(space)
        let landed = receiving ?? destination ?? space
        let changes: [Change]
        do {
            changes = try browser.family.commit(intent, from: browser)
        } catch {
            browser.tabMultiSelection.message = error.placementExplanation
            browser.shakePins(refusing: error, in: landed)
            return nil
        }
        let copies = changes.compactMap(\.tabCopied).filter { $0.workspaceID == browser.family.workspaceID }
        browser.prepareAcceptedCopies(copies, from: sources)
        if plan.selectionRevision == browser.tabMultiSelection.interactionRevision {
            reselect(after: drop, leavesSpace: receiving != nil || destination != nil, copies: copies)
        }
        return BrowserSidebarDropReceipt(
            assignment: BrowserSpaceRuntimeAssignment(space: landed),
            rows: landedRows(for: item, at: place, in: landed, copies: copies)
        )
    }

    private func landedRows(
        for item: BrowserSidebarReorderItem, at place: SidebarLandingPlace, in space: SpaceModel,
        copies: [TabCopied]
    ) -> Set<BrowserSidebarReorderItemID> {
        if case .sidebarTabCentre(let centre) = place,
            let folderID = space.shownTab(centre.tabID)?.folderID
        {
            return [.folder(folderID)]
        }
        let picks = item.rowPicks
        let roots =
            item.selection?.rootItems
            ?? (picks.folderIDs.map(BrowserSelectionItemID.folder) + picks.tabIDs.map(BrowserSelectionItemID.tab))
        let copied = Dictionary(uniqueKeysWithValues: copies.map { ($0.sourceTabID, $0.copyTabID) })
        return Set(
            roots.compactMap { root in
                if let folderID = root.folderID {
                    return space.folders.model(folderID).map { _ in .folder(folderID) }
                }
                guard let tabID = root.tabID, let tab = space.shownTab(copied[tabID] ?? tabID) else { return nil }
                return space.shownSplit(containing: tab.id).map(BrowserSidebarReorderItemID.splitGroup) ?? .tab(tab.id)
            })
    }

    /// A lifted selection stays selected where it landed, its copies in place
    /// of the tabs that stayed behind; one that `leavesSpace` is let go.
    private func reselect(after drop: BrowserSidebarReorderDrop, leavesSpace: Bool, copies: [TabCopied]) {
        guard let captured = drop.item.selection else { return }
        let selection = browser.tabMultiSelection
        if leavesSpace {
            selection.clear()
            return
        }
        let copied = Dictionary(uniqueKeysWithValues: copies.map { ($0.sourceTabID, $0.copyTabID) })
        let landed = captured.rootItems.map { root in
            guard case .tab(let id) = root, let copy = copied[id] else { return root }
            return BrowserSelectionItemID.tab(copy)
        }
        guard !selection.isPicking else {
            BrowserSidebarPicks.take(landed, in: browser)
            return
        }
        selection.selectAll(units: landed.map { [$0] })
    }
}
