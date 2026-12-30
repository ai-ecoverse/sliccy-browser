import Foundation
import Observation

/// Owns the interaction state shared by one window's sidebar and page surfaces.
@Observable
@MainActor
final class BrowserSidebarInteractionState: BrowserStoreInteractionObserving {
    /// The window whose sidebar this is, or nil for a state no window's
    /// sidebar uses.
    let windowID: UUID?
    let sidebarReorderState = BrowserSidebarReorderState()
    /// The card of the tab the window's sidebar is rested on.
    let tabPreview = BrowserTabPreviewState()
    /// The folder whose title the window's sidebar is editing, such as one it
    /// just made. The folder's row starts editing when it appears.
    var editingFolderRequest: BrowserFolderRuntimeAssignment?
    /// The last tab the window opened or stepped to, until its list takes it.
    var revealRequest: BrowserSidebarRevealRequest?
    /// The field a row's name is being edited in, and the row menu that is
    /// open, each by the id its view goes by. One can come before the one it
    /// replaces has gone, whose end must not clear it.
    private var namingFieldID: UUID?
    private var openRowMenuID: UUID?
    /// The search of the Library that has the keyboard, kept as those two are.
    private var searchFieldID: UUID?
    /// The line of cards a finger moves sideways, by the scroll region it goes
    /// by, kept as those two are.
    private var movingCardsID: UUID?
    /// The tab whose card a finger flicks up, or that is on its way since.
    private var flickedTabID: UUID?
    @ObservationIgnored weak var sidebarSpaceAccess: BrowserSpaceAccessController?
    @ObservationIgnored private var collapsedFolders: [BrowserFolderRuntimeAssignment: BrowserSidebarFolderVisibility] =
        [:]
    /// The saved tabs whose delete control waits after the sidebar unloaded
    /// them, each with the hold that last began. They belong to the window,
    /// not to a row, which the sidebar can build anew as its tab unloads.
    private var deleteHolds: [UUID: UUID] = [:]
    /// The selection each Space's list in a customized side lends, while it
    /// shows, to the layout's pinned tabs in a bar or a rail, by Space.
    private var lentSelectionStages: [UUID: BrowserSidebarSelectionStage] = [:]

    // SwiftUI can evaluate a discarded root initializer while retaining the visible model.
    static func connected(to browser: BrowserStore) -> BrowserSidebarInteractionState {
        if let existing = browser.interactionObserver as? BrowserSidebarInteractionState { return existing }
        let interaction = BrowserSidebarInteractionState(windowID: browser.windowID)
        browser.interactionObserver = interaction
        browser.core.follow(PlatformActionRequested.self, owner: interaction) { [weak interaction, weak browser] in
            guard case .revealSidebarTab(let reveal) = $0.action, let windowID = $0.windowID,
                browser?.isOpen(as: windowID) == true
            else { return }
            interaction?.revealRequest = BrowserSidebarRevealRequest(
                tabID: reveal.tabID, spaceID: reveal.spaceID, followsSelection: true)
        }
        return interaction
    }

    /// A state no window's sidebar uses, for a sidebar drawn somewhere else
    /// over the window's own store, as the Space manager's cards are: what
    /// they register never reaches the window's sidebar.
    static func detached() -> BrowserSidebarInteractionState {
        BrowserSidebarInteractionState(windowID: nil)
    }

    private init(windowID: UUID?) {
        self.windowID = windowID
    }

    // MARK: - Actions - Carrying

    /// The tab being carried, lifted in the sidebar.
    var carriedTab: BrowserTabDragItem? {
        guard let lift = sidebarReorderState.lift, case .tab(let item) = lift.item else { return nil }
        return item
    }

    /// Whether a tab is being carried.
    var carriesTab: Bool { carriedTab != nil }

    /// Whether a tab is being carried that is not one of `space`'s pins,
    /// which the pins make room for.
    func carriesTab(into space: SpaceModel) -> Bool {
        guard let tabID = carriedTab?.tabID else { return false }
        return !space.shownPins.contains { $0.id == tabID }
    }

    /// Whether a tab carried from elsewhere is aimed into `space`'s pins,
    /// which open a place for it only then.
    func aimsTab(into space: SpaceModel) -> Bool {
        carriesTab(into: space)
            && sidebarReorderState.picture.aimsIntoPins(of: BrowserSpaceRuntimeAssignment(space: space))
    }

    /// Whether something of `space` that is not saved yet is being carried: a
    /// tab, a Split View or a folder.
    func carriesUnsaved(of space: SpaceModel) -> Bool {
        guard let lift = sidebarReorderState.lift,
            lift.item.spaceAssignment == BrowserSpaceRuntimeAssignment(space: space)
        else { return false }
        if let folderID = lift.item.id.folderID {
            return space.folders.model(folderID)?.location.isDurable == false
        }
        guard case .carryTabsSection(let section) = lift.section.carrySection else { return false }
        return section.placement != .saved
    }

    // MARK: - Actions - Selection

    /// The selection `spaceID`'s list in a customized side moves between its
    /// rows and the layout's pinned tabs wherever the layout stands them, or
    /// nil while no such list shows. Reading it observes which list lends it.
    func lentSelectionStage(for spaceID: UUID) -> BrowserSidebarSelectionStage? {
        lentSelectionStages[spaceID]
    }

    /// Lends `stage`, the selection of `spaceID`'s list that now shows, to
    /// the layout's pinned tabs, in place of any list's before it.
    func lend(_ stage: BrowserSidebarSelectionStage, for spaceID: UUID) {
        guard lentSelectionStages[spaceID] !== stage else { return }
        lentSelectionStages[spaceID] = stage
    }

    /// Takes `stage` back from the pinned tabs as its list goes, unless a
    /// list that came in its place lent its own already.
    func takeBack(_ stage: BrowserSidebarSelectionStage, for spaceID: UUID) {
        guard lentSelectionStages[spaceID] === stage else { return }
        lentSelectionStages[spaceID] = nil
    }

    // MARK: - Actions - Touch

    /// Whether a tab's, split's or folder's name is being edited where the
    /// sidebar draws it.
    var isNamingRow: Bool { namingFieldID != nil }

    /// Whether the keyboard types into a field of the sidebar's own: a name,
    /// or the Library's search.
    var takesTyping: Bool { isNamingRow || searchFieldID != nil }

    /// Whether the menu of a tab, split or folder is open over the sidebar.
    var isRowMenuOpen: Bool { openRowMenuID != nil }

    /// Whether the person is working in the list by touch: carrying from it,
    /// naming something in it, or reading a row's menu or held card. The list
    /// must not move under them meanwhile. A folder's name counts by its
    /// field, not by `editingFolderRequest`, which stays when the field goes
    /// with its folder, as when the saved tabs close around it.
    var isWorkedInByTouch: Bool {
        sidebarReorderState.hasLiftInFlight || isNamingRow || isRowMenuOpen
            || tabPreview.shown?.isHeldByTouch == true
    }

    /// Whether what the person is doing keeps a finger from moving a card out
    /// of the list. A row's menu does only where the finger rested first: the
    /// system makes a menu's rows for any slow touch, before it opens one.
    func keepsFinger(thatRested hasRested: Bool) -> Bool {
        hasRested
            ? isWorkedInByTouch
            : sidebarReorderState.hasLiftInFlight || isNamingRow || tabPreview.shown?.isHeldByTouch == true
    }

    /// Notes that the field `fieldID` now edits a row's name.
    func beginNamingRow(in fieldID: UUID) {
        namingFieldID = fieldID
    }

    /// Notes that the field `fieldID` has gone, unless another took its place.
    func endNamingRow(in fieldID: UUID) {
        guard namingFieldID == fieldID else { return }
        namingFieldID = nil
    }

    /// Notes that the Library's search `fieldID` now has the keyboard.
    func beginSearching(in fieldID: UUID) {
        searchFieldID = fieldID
    }

    /// Notes that the search `fieldID` has given the keyboard back or gone,
    /// unless another took its place.
    func endSearching(in fieldID: UUID) {
        guard searchFieldID == fieldID else { return }
        searchFieldID = nil
    }

    /// Notes that the row menu `menuID` has opened.
    func rowMenuDidOpen(_ menuID: UUID) {
        openRowMenuID = menuID
    }

    /// Notes that the row menu `menuID` has closed, unless another opened
    /// since.
    func rowMenuDidClose(_ menuID: UUID) {
        guard openRowMenuID == menuID else { return }
        openRowMenuID = nil
    }

    /// Forgets whichever row menu was open, as a touch on the list shows that
    /// none is: an open menu takes every touch itself.
    func forgetRowMenu() {
        guard isRowMenuOpen else { return }
        openRowMenuID = nil
    }

    // MARK: - Actions - Paging

    /// Whether something in flight owns the horizontal axis, so the Space
    /// strip must not page under it: a lift, or a line of cards that follows
    /// the finger sideways itself.
    var ownsHorizontalAxis: Bool { sidebarReorderState.hasLiftInFlight || movingCardsID != nil }

    /// Notes that a finger now moves the line of cards in the scroll region
    /// `regionID`.
    func beginMovingCards(in regionID: UUID) {
        movingCardsID = regionID
    }

    /// Notes that no finger moves the line of cards in the scroll region
    /// `regionID` any longer, unless another took its place.
    func endMovingCards(in regionID: UUID) {
        guard movingCardsID == regionID else { return }
        movingCardsID = nil
    }

    // MARK: - Actions - Flicking

    /// Whether a finger moves a card out of its list, or of an open group,
    /// which must not cut it off meanwhile.
    var isFlickingCard: Bool { flickedTabID != nil }

    /// Notes that a finger now moves the card of the tab `tabID` out.
    func beginFlicking(_ tabID: UUID) {
        guard flickedTabID != tabID else { return }
        flickedTabID = tabID
    }

    /// Notes that the card of the tab `tabID` is back in its place or gone,
    /// unless another one moves since.
    func endFlicking(_ tabID: UUID) {
        guard flickedTabID == tabID else { return }
        flickedTabID = nil
    }

    // MARK: - Actions - Ending

    func cancel() {
        movingCardsID = nil
        flickedTabID = nil
        sidebarReorderState.cancel()
        tabPreview.dismiss()
    }

    func browserWillResetSession() {
        revealRequest = nil
        namingFieldID = nil
        openRowMenuID = nil
        searchFieldID = nil
        cancel()
        prune(keeping: [])
    }

    /// The tabs a collapsed folder keeps on screen belong to the window, not a
    /// disposable SwiftUI row. Separate boxes keep updates local to the affected folder.
    func collapsedFolderVisibility(for assignment: BrowserFolderRuntimeAssignment) -> BrowserSidebarFolderVisibility {
        if let existing = collapsedFolders[assignment] { return existing }
        let visibility = BrowserSidebarFolderVisibility()
        collapsedFolders[assignment] = visibility
        return visibility
    }

    func reconcileCollapsedFolder(
        _ assignment: BrowserFolderRuntimeAssignment, isExpanded: Bool, selectedTabID: UUID?,
        folderTabIDs: [UUID], residentFolderTabIDs: [UUID], loadedFolderTabIDs: [UUID]
    ) {
        let visibility = collapsedFolderVisibility(for: assignment)
        var next = visibility.state
        if visibility.wasExpanded != isExpanded {
            next.expansionDidChange(
                isExpanded: isExpanded, selectedTabID: selectedTabID, folderTabIDs: folderTabIDs,
                residentFolderTabIDs: residentFolderTabIDs)
        }
        next.selectionDidChange(isExpanded: isExpanded, selectedTabID: selectedTabID, folderTabIDs: folderTabIDs)
        next.residencyDidChange(
            isExpanded: isExpanded, selectedTabID: selectedTabID, residentFolderTabIDs: residentFolderTabIDs,
            loadedFolderTabIDs: loadedFolderTabIDs)
        visibility.wasExpanded = isExpanded
        if next != visibility.state { visibility.state = next }
    }

    /// Starts renaming the folder `folderID` of `space` where the sidebar draws
    /// it, as a group is named the moment it is made.
    func beginRenaming(folder folderID: UUID, in space: SpaceModel) {
        editingFolderRequest = BrowserFolderRuntimeAssignment(
            folderID: folderID, spaceID: space.id, profileID: space.profileID)
    }

    /// Takes the rows a closed folder keeps again, as though it closed now, as
    /// when it turns into a group or back and its new kind keeps other rows.
    func rekeepCollapsedFolder(
        _ assignment: BrowserFolderRuntimeAssignment, isExpanded: Bool, selectedTabID: UUID?,
        folderTabIDs: [UUID], residentFolderTabIDs: [UUID]
    ) {
        let visibility = collapsedFolderVisibility(for: assignment)
        var next = visibility.state
        next.expansionDidChange(
            isExpanded: isExpanded, selectedTabID: selectedTabID, folderTabIDs: folderTabIDs,
            residentFolderTabIDs: residentFolderTabIDs)
        if next != visibility.state { visibility.state = next }
    }

    /// Forgets the kept rows of folders none of `spaces` holds any longer.
    func pruneCollapsedFolders(keepingFoldersOf spaces: [SpaceModel]) {
        let kept = spaces.flatMap { space in
            space.folders.models.map {
                BrowserFolderRuntimeAssignment(folderID: $0.id, spaceID: space.id, profileID: space.profileID)
            }
        }
        prune(keeping: kept)
    }

    private func prune(keeping kept: [BrowserFolderRuntimeAssignment]) {
        let valid = Set(kept)
        for assignment in Array(collapsedFolders.keys) where !valid.contains(assignment) {
            let removed = collapsedFolders.removeValue(forKey: assignment)
            removed?.state = BrowserCollapsedFolderTabVisibilityState()
        }
    }

    // MARK: - Actions - Delete hold

    /// Whether the delete control of the saved tab `tabID` is held back.
    func holdsDelete(of tabID: UUID) -> Bool {
        deleteHolds[tabID] != nil
    }

    /// Holds back the delete control of the saved tab `tabID` for `duration`,
    /// so the second click or tap of a double one on unload never deletes it.
    func holdDelete(of tabID: UUID, for duration: Duration) {
        let hold = UUID()
        deleteHolds[tabID] = hold
        Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard let self, self.deleteHolds[tabID] == hold else { return }
            self.deleteHolds[tabID] = nil
        }
    }
}

@Observable
@MainActor
final class BrowserSidebarFolderVisibility {
    var state = BrowserCollapsedFolderTabVisibilityState()
    @ObservationIgnored var wasExpanded: Bool?
}
