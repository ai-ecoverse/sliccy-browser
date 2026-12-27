import Foundation

/// What this window shows, read from the core's read model: the Space on
/// screen and the tab it shows there. Each reads only the slots it names.
extension BrowserStore {
    // MARK: - Variables

    /// The Space this window shows, or showed last once the core closed the
    /// window; nil while it is being deleted or once the core no longer holds
    /// it.
    var shownSpace: SpaceModel? {
        let spaceID = windowModel?.shownSpaceID ?? selectedSpaceID
        guard !isDeleting(spaceID) else { return nil }
        return spaceModel(spaceID)
    }

    /// The tab this window shows in the Space it shows, or nil for none: one
    /// the Space holds, or a pinned tab its group shares.
    var shownTab: TabStateModel? {
        guard let space = shownSpace, let tabID = selectedTabID(in: space.id) else { return nil }
        return space.shownTab(tabID)
    }

    /// The Spaces of this window's workspace, in order.
    var spaceModels: [SpaceModel] {
        workspaceModel?.spaces.models ?? []
    }

    /// The tabs this window's content shows side by side, in column order.
    var shownCards: [TabStateModel] {
        guard let space = shownSpace else { return [] }
        return cards(in: space)
    }

    /// Where the tab this window shows lives, for the page and palette
    /// actions that name a tab by its Space and profile.
    var shownTabAssignment: BrowserTabRuntimeAssignment? {
        guard let space = shownSpace, let tab = shownTab else { return nil }
        return BrowserTabRuntimeAssignment(tabID: tab.id, spaceID: space.id, profileID: space.profileID)
    }

    /// Whether this window went to the Space it shows for the tab it shows
    /// there, as for a link sent to that Space or a tab it followed. That tab
    /// opens, while a Space entered for itself shows a Start Page in place of
    /// a tab with no page.
    var cameForTab: Bool {
        windowModel?.cameForTab == true
    }

    // MARK: - Actions - Reading

    /// Whether this window lays every Space it can show out over its pages,
    /// as the Space manager does.
    var showsSpaceManager: Bool {
        windowModel?.showsSpaceManager == true
    }

    /// Whether this window lays out `spaceID`'s sidebar for a person to work
    /// in, as the core's `Window.Presents` says: the Space it shows, or, while
    /// it shows the Space manager, every Space it can show.
    func presentsSpace(_ spaceID: UUID) -> Bool {
        spaceID == selectedSpaceID || (showsSpaceManager && availableSpaces.contains { $0.id == spaceID })
    }

    /// The tabs this window's content shows side by side in `space`, in
    /// column order: in a Space it doesn't show, the ones it shows on
    /// entering it. None where it shows no tab there.
    func cards(in space: SpaceModel) -> [TabStateModel] {
        (windowModel?.cards(in: space.id)?.tabIDs ?? []).compactMap { space.shownTab($0) }
    }

    /// The card the address field and page commands speak for in `space`:
    /// the tab this window shows there or, in a Space it doesn't show, the
    /// one it shows on entering it. A split's deck draws that tab last.
    func focusedCard(in space: SpaceModel) -> TabStateModel? {
        guard let cards = windowModel?.cards(in: space.id) else { return nil }
        let tabID = cards.splitGroupID == nil ? cards.tabIDs.first : cards.focusedDeck.last
        return tabID.flatMap { space.shownTab($0) }
    }

    /// The Space `assignment` names, while this device is not deleting it and
    /// it keeps that profile.
    func spaceModel(matching assignment: BrowserSpaceRuntimeAssignment) -> SpaceModel? {
        guard !isDeleting(assignment.spaceID), let space = spaceModel(assignment.spaceID),
            space.profileID == assignment.profileID
        else { return nil }
        return space
    }

    /// The Spaces this device is deleting, here or in the core.
    var deletingSpaceIDs: Set<UUID> {
        family.locallyDeletingSpaceIDs.union(spaceModels.filter(\.isDeleting).map(\.id))
    }

    /// Whether this device is deleting the Space, here or in the core.
    func isDeleting(_ spaceID: UUID) -> Bool {
        family.locallyDeletingSpaceIDs.contains(spaceID) || spaceModel(spaceID)?.isDeleting == true
    }

    /// Whether this window can run `command` now by what it shows. Commands
    /// that act on a page also ask the page's engine.
    func allows(_ command: BrowserCommand) -> Bool {
        windowModel?.unavailableCommands.contains(command) == false
    }
}
