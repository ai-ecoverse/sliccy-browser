import SwiftUI

/// What the pieces of a wide window's layout draw from and act on, the same
/// for one in a bar, down a side, in a rail or in the system's column.
@MainActor
struct MobileLayoutPieceContext {
    // MARK: - Variables

    let model: MobileBrowserRootModel
    /// The Space whose tabs a piece shows, or nil for the one the window
    /// shows, which a piece that pages with the Spaces does not wait for.
    var space: SpaceModel?
    /// Where the More button lies whose menu a piece is a row of, or nil for
    /// one anywhere else.
    var menuFrame: CGRect?
    /// Opens Site Controls from the More menu whose row stands for their
    /// button, or nil anywhere else.
    var openSiteControls: (() -> Void)?
    let address: Binding<String>
    let isAddressEditing: Binding<Bool>
    /// Where the address field and the palette it grows into meet.
    let chromeNamespace: Namespace.ID
    /// Where a tab's row and its page meet.
    let tabPromotionNamespace: Namespace.ID
    let commandPaletteHandoff: BrowserCommandPaletteHandoff
    /// Whether the Library is open, down the sidebar or in a sheet.
    let libraryIsOpen: Bool
    let toggleLibrary: () -> Void
    /// Opens the Library on one of its lists.
    let openLibraryList: (BrowserUtilitySurface) -> Void
    let openLocation: () -> Void
    let submitAddress: () -> Void
    let openNewTab: () -> Void
    let selectTab: (UUID) -> Void
    let reopenClosedTab: (UUID, BrowserSpaceRuntimeAssignment) -> Void
    let selectSpace: (UUID) -> Void

    var browser: BrowserStore { model.browser }
    var pages: MobileBrowserPageStore { model.pages }
    var spaceAccess: BrowserSpaceAccessController { model.spaceAccess }

    /// The Space a piece shows the tabs of.
    var shownSpace: SpaceModel? { space ?? browser.shownSpace }

    /// Whether the window is being arranged, when a held piece is carried
    /// rather than opening its menu.
    var isArranging: Bool { model.windowLayout.editing.isActive }

    /// How large a person sized `piece`, or nil for one that stands as large
    /// as what it holds.
    func sizing(of piece: LayoutPiece) -> TouchPieceSizing? {
        model.windowLayout.current?.sizings.first { $0.pieceID == piece.id }
    }

    /// The buttons of a group that show now: all but those that hide while
    /// their command can't run. The editor shows every one.
    func shownButtons(of group: LayoutPiece, commands: MobileCommandActions?) -> [LayoutPiece] {
        guard !isArranging else { return group.buttons }
        return group.buttons.filter { button in
            guard let cell = button.actions?.cells.first, cell.hides, let command = cell.command else { return true }
            return MobileLayoutAction.of(command, in: self, commands: commands).isAvailable
        }
    }

    /// What a finger, and a trackpad beside it, can do with the pieces. Rows
    /// are picked in the sidebar's list alone, which shows what is picked.
    var capabilities: BrowserInteractionCapabilities {
        BrowserInteractionCapabilities(
            supportsHover: true, supportsTouch: true, reservesReorderSectionZones: true,
            pairsRowWithPromotedSurface: false, supportsMultiSelection: false)
    }

    /// Whether the shown Space is locked, when nothing new opens in it.
    var spaceIsLocked: Bool { browser.shownSpace.map(spaceAccess.isLocked) ?? true }

    /// What acts on the page the window shows, or nil while it shows none.
    var pageActions: MobileSelectedPageActionPort? {
        MobileSelectedPageActionPort(browser: browser, pages: pages, spaceAccess: spaceAccess)
    }

    func navigationPort(running commands: MobileCommandActions?) -> BrowserSidebarNavigationPort {
        BrowserSidebarNavigationPort(commands: commands, browser: browser) { [openLibraryList] in
            openLibraryList(.history)
        }
    }

    /// The end of the window's top edge that holds its own buttons, which the
    /// first line there keeps clear of.
    var windowButtonsSide: Edge.Set { model.windowGeometry.windowButtonsEdge == .trailing ? .trailing : .leading }

    /// The accent of the Space the window shows.
    var accent: Color { browser.shownSpace?.settings.paint.primary.color ?? CrestBrandTheme.accent }

    // MARK: - Actions - Spaces

    /// The same context for the tabs of `space`, which the pager draws beside
    /// the shown one.
    func of(_ space: SpaceModel) -> MobileLayoutPieceContext {
        var context = self
        context.space = space
        return context
    }

    /// Goes to a Space, which slides in first where the sidebar's pager can
    /// show it, so the slide doesn't wait for the window to lay it out.
    func go(to spaceID: UUID, through pager: SpacePagerPresentation?) {
        guard spaceID != browser.selectedSpaceID, pager?.choose(spaceID) != true else { return }
        selectSpace(spaceID)
    }

    // MARK: - Actions - Address

    /// The address field with `heldButtons` at its ends.
    func addressConfiguration(
        holding heldButtons: BrowserAddressHeldButtons
    ) -> BrowserSidebarAddressFieldConfiguration {
        let page = pageActions?.activePage
        let spaceID = browser.selectedSpaceID
        let ownAddress = browser.selectedTabID(in: spaceID)
            .flatMap { browser.spaceModel(spaceID)?.shownTab($0)?.url }
        return BrowserSidebarAddressFieldConfiguration(
            text: address, isEditing: isAddressEditing,
            displayAddress: page?.live.displayAddress ?? browser.shownTab?.displayAddress,
            isSecure: PageSecurity.isSecure(page: page?.live, storedAddress: browser.shownTab?.url),
            progress: page?.estimatedProgress ?? 0, isLoading: page?.live.isLoading == true, hasResidentPage: false,
            capabilities: capabilities, activate: openLocation, submit: submitAddress,
            morphNamespace: chromeNamespace, spaceID: spaceID, spaceHasAddress: ownAddress?.isEmpty == false,
            commandPaletteHandoff: commandPaletteHandoff,
            ownAccent: browser.shownSpace?.settings.paint.primary, heldButtons: heldButtons)
    }

    // MARK: - Actions - Tabs

    /// The lists of `space`, for its rows, pinned tabs and chips.
    func list(of space: SpaceModel) -> BrowserSidebarListContext? {
        BrowserSidebarListContext(
            of: space, browser: browser, pages: pages, spaceAccess: spaceAccess, capabilities: capabilities,
            reorderState: model.sidebarInteraction.sidebarReorderState, promotionNamespace: tabPromotionNamespace,
            selectTab: selectTab)
    }

    /// The tabs one of the sidebar's rows stands for: itself, a split's, or all
    /// in a folder.
    func tabs(of row: SidebarRow, in space: SpaceModel) -> [UUID] {
        row.kind == .folder ? space.tabIDs(inFolder: row.id) : row.members
    }

    /// Whether the window shows a tab of `row` in `space`.
    func shows(_ row: SidebarRow, in space: SpaceModel) -> Bool {
        guard let window = browser.windowModel else { return false }
        return tabs(of: row, in: space).contains { window.showsTab($0, in: space.id) }
    }

    /// The first of `rows` with a tab the window shows.
    func shownRow(of rows: [SidebarRow], in space: SpaceModel) -> SidebarRow? {
        rows.first { shows($0, in: space) }
    }

    /// Closes a tab of `space` as closing its row in the sidebar does.
    func close(_ tabID: UUID, in space: SpaceModel) {
        browser.closeTab(tabID, in: space.id)
    }

    // MARK: - Actions - Media

    /// The icon of the tab that plays, for its widget.
    func faviconData(of assignment: BrowserTabRuntimeAssignment) -> Data? {
        guard browser.spaceModel(matching: assignment.spaceAssignment)?.shownTab(assignment.tabID) != nil
        else { return nil }
        return browser.core.state.favicons.image(of: assignment.tabID)
    }

    /// Goes to the tab that plays, unlocking its Space first.
    func showMedia(of assignment: BrowserTabRuntimeAssignment) {
        Task { @MainActor in
            guard
                pages.containsResidentPage(matching: assignment),
                let space = browser.spaceModel(matching: assignment.spaceAssignment),
                space.shownTab(assignment.tabID) != nil, await spaceAccess.unlock(space)
            else { return }
            selectSpace(assignment.spaceID)
            selectTab(assignment.tabID)
        }
    }
}
