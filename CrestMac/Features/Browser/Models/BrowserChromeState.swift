import AppKit
import Observation
import SwiftUI

// MARK: - Types

/// Site Controls a command asked to show for one page.
struct BrowserSiteControlsRequest: Equatable {
    /// The page whose Site Controls open.
    let page: ObjectIdentifier
    /// The page of Site Controls they open on, or nil for their root.
    let destination: SiteControlsPage?
    /// Tells two requests for the same page apart, so asking again opens it
    /// again.
    let id = UUID()
}

@Observable
@MainActor
final class BrowserChromeState {
    // MARK: - Variables

    let utilityPresentation = BrowserUtilityPresentationState()
    /// The notice this window shows at its top.
    let notices = BrowserNotices()
    /// The window's Space pager, which slides to a Space a command chooses
    /// before the window selects it, as it does for one clicked.
    let spacePagerPresentation = SpacePagerPresentation()
    var columnVisibility: NavigationSplitViewVisibility {
        get { observed(\.columnVisibilityStorage, as: \.columnVisibility) }
        set { publish(newValue, into: \.columnVisibilityStorage, as: \.columnVisibility) }
    }
    @ObservationIgnored private var columnVisibilityStorage: NavigationSplitViewVisibility
    /// Whether the undocked sidebar is floating over the page, as it does while
    /// the pointer rests at the window's edge.
    var isFloatingSidebarPresented: Bool {
        get { observed(\.isFloatingSidebarPresentedStorage, as: \.isFloatingSidebarPresented) }
        set { publish(newValue, into: \.isFloatingSidebarPresentedStorage, as: \.isFloatingSidebarPresented) }
    }
    @ObservationIgnored private var isFloatingSidebarPresentedStorage = false
    /// Whether a page shows alone in full screen with the sidebar hover area
    /// still live, where a docked sidebar gives way to the edge reveal.
    var revealsSidebarOverFullscreenPage: Bool {
        get { observed(\.revealsSidebarOverFullscreenPageStorage, as: \.revealsSidebarOverFullscreenPage) }
        set {
            publish(newValue, into: \.revealsSidebarOverFullscreenPageStorage, as: \.revealsSidebarOverFullscreenPage)
        }
    }
    @ObservationIgnored private var revealsSidebarOverFullscreenPageStorage = false
    /// Whether the window is on its way out of full screen, until its toolbar
    /// shows again. AppKit closes every popover a window shows as its toolbar
    /// does, so none opens on its own before then.
    var isLeavingFullScreen: Bool {
        get { observed(\.isLeavingFullScreenStorage, as: \.isLeavingFullScreen) }
        set { publish(newValue, into: \.isLeavingFullScreenStorage, as: \.isLeavingFullScreen) }
    }
    @ObservationIgnored private var isLeavingFullScreenStorage = false
    private(set) var commandPaletteMode: BrowserCommandPaletteMode? {
        get { observed(\.commandPaletteModeStorage, as: \.commandPaletteMode) }
        set { publish(newValue, into: \.commandPaletteModeStorage, as: \.commandPaletteMode) }
    }
    @ObservationIgnored private var commandPaletteModeStorage: BrowserCommandPaletteMode?
    let addressEdit = BrowserAddressEdit()
    /// The palette the window opened last, which Open Location reaches while
    /// it edits an address.
    @ObservationIgnored weak var openPalette: BrowserCommandPaletteModel?
    /// Where the address field stands in a bar of the window.
    let addressFieldPlace = BrowserLayoutFieldPlace()
    /// Whether the palette was opened at the address field in its bar, rather
    /// than over the window's middle. It stays as it opened, whatever hides
    /// or comes out meanwhile.
    private(set) var paletteStandsAtField: Bool {
        get { observed(\.paletteStandsAtFieldStorage, as: \.paletteStandsAtField) }
        set { publish(newValue, into: \.paletteStandsAtFieldStorage, as: \.paletteStandsAtField) }
    }
    @ObservationIgnored private var paletteStandsAtFieldStorage = false
    private(set) var addressFocusRequest = 0
    /// The page of Site Controls a command asked to show, such as Show QR
    /// Code, which the Site Controls of the page it names open on.
    private(set) var siteControlsRequest: BrowserSiteControlsRequest?
    /// The button whose press the core is answering now, which what opens for
    /// it comes out of; nil for a key, a menu or the palette.
    @ObservationIgnored private(set) var commandOrigin: BrowserLayoutAnchor?
    private(set) var startPageFocusRequest = 0
    /// Counts the Space changes a shortcut made, so the window can show its
    /// hidden sidebar for a moment after each one.
    private(set) var spaceShortcutSidebarRequest = 0
    /// The recent tabs a held Most Recent Tab shortcut shows over the window,
    /// or nil while none shows.
    var recentTabs: RecentTabSwitcherModel? {
        get { observed(\.recentTabsStorage, as: \.recentTabs) }
        set {
            guard recentTabsStorage !== newValue else { return }
            recentTabsStorage = newValue
            withMutation(keyPath: \.recentTabs) {}
        }
    }
    @ObservationIgnored private var recentTabsStorage: RecentTabSwitcherModel?
    /// The layout editor laid over the window while it is open, or nil.
    private(set) var layoutEditor: BrowserLayoutEditorSession? {
        get { observed(\.layoutEditorStorage, as: \.layoutEditor) }
        set {
            guard layoutEditorStorage !== newValue else { return }
            layoutEditorStorage = newValue
            withMutation(keyPath: \.layoutEditor) {}
        }
    }
    @ObservationIgnored private var layoutEditorStorage: BrowserLayoutEditorSession?
    /// Whether the Library's flyout from a customized layout's bar stands
    /// over the page, so the bars take the presses there. Read at each hit.
    @ObservationIgnored var isBarFlyoutShown = false
    /// Which side of a customized layout has a list out over the page.
    @ObservationIgnored let sideFlyouts = BrowserShellStageSideFlyouts()
    /// Whether anything of a customized layout's stands over the page and
    /// takes the presses there. Read at each hit.
    var isLayoutFlyoutShown: Bool { isBarFlyoutShown || sideFlyouts.isShown }
    /// What brings out each side and bar of the layout that hides until
    /// pointed at.
    private let edgeReveals = Dictionary(
        LayoutEdge.all.map { ($0, BrowserLayoutEdgeReveal()) }, uniquingKeysWith: { first, _ in first })
    /// Whether the window shows its page only: the sidebar and every side
    /// and bar of a customized layout hide until the pointer reaches them.
    private(set) var showsPageOnly: Bool {
        get { observed(\.showsPageOnlyStorage, as: \.showsPageOnly) }
        set { publish(newValue, into: \.showsPageOnlyStorage, as: \.showsPageOnly) }
    }
    @ObservationIgnored private var showsPageOnlyStorage = false
    /// Whether the sidebar was docked when the window began showing its
    /// page only, so it docks again when it ends.
    @ObservationIgnored private var pageOnlyDocksSidebar = false
    /// How big the window's content stands, which the core places the
    /// window's layout for.
    var windowSize: CGSize {
        get { observed(\.windowSizeStorage, as: \.windowSize) }
        set { publish(newValue, into: \.windowSizeStorage, as: \.windowSize) }
    }
    @ObservationIgnored private var windowSizeStorage = CGSize.zero

    var isCommandPalettePresented: Bool {
        commandPaletteMode != nil
    }

    /// Whether the palette is open to edit the shown tab's address.
    var isEditingLocation: Bool {
        guard case .editLocation = commandPaletteMode else { return false }
        return true
    }

    /// Whether one of the Library's lists shows, with its search field, which
    /// Find goes to.
    var showsUtilitySearch: Bool {
        utilityPresentation.surface != nil && (columnVisibility != .detailOnly || isFloatingSidebarPresented)
    }

    // MARK: - Initializers

    init(sidebarIsPresented: Bool = true) {
        columnVisibilityStorage = sidebarIsPresented ? .all : .detailOnly
    }

    // MARK: - Actions - Commands

    /// Runs `command` for a press of `origin`, which the window's performer
    /// finds while it does what the core asks.
    func answering(_ origin: BrowserLayoutAnchor?, _ command: () -> Void) {
        commandOrigin = origin
        defer { commandOrigin = nil }
        command()
    }

    // MARK: - Actions - Sidebar

    /// Hiding cancels utility presentation and pending input before an asynchronous view update can mount it.
    func hideSidebar() {
        utilityPresentation.dismiss()
        columnVisibility = .detailOnly
    }

    func showSidebar() {
        columnVisibility = .all
    }

    /// Shows the page only, hiding the sidebar and every side and bar until
    /// the pointer reaches it, or brings them back as they were.
    func togglePageOnly() {
        if showsPageOnly {
            showsPageOnly = false
            if pageOnlyDocksSidebar { showSidebar() }
            pageOnlyDocksSidebar = false
        } else {
            pageOnlyDocksSidebar = columnVisibility != .detailOnly
            showsPageOnly = true
            hideSidebar()
        }
    }

    /// Brings `surface` up in the sidebar. Every route to History, Archive and
    /// Downloads comes through here, so none can open its list in a sidebar no
    /// one can see: a hidden sidebar docks first, and one floating over the
    /// page keeps floating.
    func presentUtility(_ surface: BrowserUtilitySurface) {
        if columnVisibility == .detailOnly, !isFloatingSidebarPresented {
            showSidebar()
        }
        utilityPresentation.present(surface)
    }

    /// Utility shortcuts preserve the docked preference and toggle a floating sidebar when hidden.
    func toggleUtility(_ surface: BrowserUtilitySurface) {
        if utilityPresentation.surface == surface,
            columnVisibility != .detailOnly || isFloatingSidebarPresented
        {
            utilityPresentation.dismiss(surface)
            if columnVisibility == .detailOnly {
                isFloatingSidebarPresented = false
            }
        } else {
            if columnVisibility == .detailOnly {
                isFloatingSidebarPresented = true
            }
            presentUtility(surface)
        }
    }

    func handleWebContentInteraction() {
        guard columnVisibility != .detailOnly || !isFloatingSidebarPresented else { return }
        utilityPresentation.dismiss()
    }

    // MARK: - Actions - Hiding Edges

    /// What brings out the side or bar along `edge` while it hides.
    func reveal(along edge: LayoutEdge) -> BrowserLayoutEdgeReveal {
        edgeReveals[edge, default: BrowserLayoutEdgeReveal()]
    }

    // MARK: - Actions - Layout Editor

    /// Lays the layout editor over the window, editing the layout `core`
    /// keeps, or takes it away while it shows.
    func toggleLayoutEditor(with core: CrestCore) {
        if layoutEditor == nil { openLayoutEditor(with: core) } else { closeLayoutEditor() }
    }

    func openLayoutEditor(with core: CrestCore) {
        guard layoutEditor == nil else { return }
        dismissCommandPalette()
        utilityPresentation.dismiss()
        layoutEditor = BrowserLayoutEditorSession(core: core)
    }

    func closeLayoutEditor() {
        layoutEditor?.end()
        layoutEditor = nil
    }

    // MARK: - Actions - Command Palette

    func openLocation(_ address: String = "") {
        open(.editLocation(address))
    }

    /// Edits `address`. An address already open stays open, and its field
    /// takes the keyboard with everything in it selected, as Open Location's
    /// keys do in other browsers.
    func editLocation(_ address: String) {
        guard isEditingLocation else {
            openLocation(address)
            return
        }
        addressEdit.reopen()
        openPalette?.selectForEditing?()
    }

    func presentCommandPalette() {
        open(.newTab)
    }

    /// Shows the palette in `mode`. A palette that appears holds what the
    /// person types from now on until its field takes the keyboard.
    private func open(_ mode: BrowserCommandPaletteMode) {
        if commandPaletteMode != mode { BrowserCommandPaletteTypeahead.hold(in: NSApp.keyWindow) }
        paletteStandsAtField =
            BrowserDeviceAppearanceStore.shared.palettesAtField.contains(mode.surface)
            && addressFieldPlace.isInView(of: windowSize)
        commandPaletteMode = mode
    }

    func openNewTab(isStartPageSelected: Bool) {
        // A Start Page closes the command bar into its own field below.
        if isCommandPalettePresented, !isStartPageSelected {
            dismissCommandPalette()
            return
        }
        guard isStartPageSelected else {
            presentCommandPalette()
            return
        }
        commandPaletteMode = nil
        startPageFocusRequest &+= 1
    }

    /// Whether the palette is open at the address field of the bar along
    /// `edge`, which it keeps out while it is.
    func holdsPalette(along edge: LayoutEdge) -> Bool {
        isCommandPalettePresented && paletteStandsAtField && addressFieldPlace.place?.edge == edge
    }

    /// Asks the window to show its hidden sidebar for a moment, after a
    /// shortcut moved it to another Space.
    func requestSpaceShortcutSidebar() {
        spaceShortcutSidebarRequest &+= 1
    }

    func dismissCommandPalette() {
        BrowserCommandPaletteTypeahead.release(ignoringEdits: addressEdit.isOpening)
        commandPaletteMode = nil
    }

    // MARK: - Actions - Site Controls

    /// Asks the Site Controls of `page` to open on `destination`, or on their
    /// root.
    func requestSiteControls(_ destination: SiteControlsPage? = nil, for page: BrowserPage) {
        siteControlsRequest = BrowserSiteControlsRequest(page: ObjectIdentifier(page), destination: destination)
    }

    /// Whether a command asked for the Site Controls of `page` and they
    /// haven't opened yet.
    func asksForSiteControls(of page: BrowserPage) -> Bool {
        siteControlsRequest?.page == ObjectIdentifier(page)
    }

    /// What a command asked of the Site Controls of `page`, which only they
    /// take, once; nil when nothing was asked of them.
    func takeSiteControlsRequest(for page: BrowserPage) -> BrowserSiteControlsRequest? {
        guard let request = siteControlsRequest, request.page == ObjectIdentifier(page) else { return nil }
        siteControlsRequest = nil
        return request
    }

    // MARK: - Actions - Notices

    /// Shows `notice` at the top of this window, replacing any notice already
    /// there.
    func showNotice(_ notice: BrowserNotice) {
        notices.show(notice)
    }
}

extension BrowserChromeState: BrowserStoreFirstObservable {}
