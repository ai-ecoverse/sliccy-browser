import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class BrowserRootModel {
    // MARK: - Variables

    let browser: BrowserStore
    let sidebarInteraction: BrowserSidebarInteractionState
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    let spaceAccess: BrowserSpaceAccessController
    let windowState: BrowserWindowStateStore?
    /// The window this model shows. A private window keeps no window state,
    /// so its pages name it.
    var windowID: UUID { windowState?.id ?? pages.windowID }
    let layoutPersistence: BrowserWindowLayoutPersistence
    let startupBehavior: StartupBehavior
    /// What the Space manager over the window carries, from its cards or
    /// out of the Library in the sidebar, or nil while it shows none. The
    /// Space manager keeps its own and lends it here while it shows.
    var spaceBoardDrag: BrowserSpaceBoardDrag?
    /// Whose settings the Space manager over the window shows beside a card.
    let spaceManager = BrowserSpaceManagerState()
    /// Where a Space swipe stands, for the layout's pieces that slide with
    /// it across a bar or down a rail.
    let layoutSwipe = BrowserLayoutSpaceSwipe()
    /// The plans the window last drew its layout from.
    let plans = BrowserLayoutPlans()
    /// The selection the layout glides between its pinned tiles and open
    /// tabs' chips, over the window.
    let layoutSelection = BrowserLayoutSelection()

    var address = "" {
        didSet {
            let spaceID = browser.shownSpace?.id
            if addressSpaceID != spaceID { addressSpaceID = spaceID }
        }
    }
    /// The Space the window showed when its field last took an address. The
    /// window brings the field to a Space's address a moment after it shows
    /// the Space.
    private(set) var addressSpaceID: UUID?
    var isAddressEditing = false
    /// Keep binding construction outside view evaluation: constructing a
    /// closure-backed binding reads its initial value. Reuse it so containers
    /// forwarding the binding do not observe the address themselves.
    @ObservationIgnored private(set) lazy var addressBinding = Binding<String>(
        get: { @MainActor [weak self] in self?.address ?? "" },
        set: { @MainActor [weak self] address in
            guard let self, self.address != address else { return }
            self.address = address
        }
    )
    @ObservationIgnored private(set) lazy var isAddressEditingBinding = Binding<Bool>(
        get: { @MainActor [weak self] in self?.isAddressEditing ?? false },
        set: { @MainActor [weak self] isEditing in
            guard let self, self.isAddressEditing != isEditing else { return }
            self.isAddressEditing = isEditing
        }
    )
    var isPrepared = false
    var isBrowserPrepared: Bool { isPrepared }
    @ObservationIgnored private var isPreparingBrowser = false
    /// What the core last said of the window's commands, which its views draw.
    @ObservationIgnored private let commandReadings = BrowserCommandReadingsCache()
    /// The window's chrome keeps it, so a command that presents a sidebar list
    /// knows whether the sidebar is already on screen.
    var isFloatingSidebarPresented: Bool {
        get { chrome.isFloatingSidebarPresented }
        set { chrome.isFloatingSidebarPresented = newValue }
    }
    private(set) var isSidebarSurfaceHovered = false
    /// The chrome this window draws over its Split View cards.
    let splitCoveringChrome = BrowserSplitCoveringChrome()
    /// Whether the floating sidebar came out because the pointer reached the
    /// window edge, rather than from a click, command or page request.
    private(set) var isFloatingSidebarRevealedByPointer = false
    /// Puts away the sidebar a Space shortcut brought out, once it has shown
    /// long enough; nil when no shortcut is showing it.
    @ObservationIgnored private var spaceShortcutSidebarTask: Task<Void, Never>?
    var isWindowFocused: Bool {
        get { observed(\.isWindowFocusedStorage, as: \.isWindowFocused) }
        set { publish(newValue, into: \.isWindowFocusedStorage, as: \.isWindowFocused) }
    }
    @ObservationIgnored private var isWindowFocusedStorage = true
    /// Built once, like the address bindings, so the shell that hands it to
    /// its focus bridge never observes the window's focus itself.
    @ObservationIgnored private(set) lazy var isWindowFocusedBinding = Binding<Bool>(
        get: { @MainActor [weak self] in self?.isWindowFocused ?? false },
        set: { @MainActor [weak self] isFocused in
            guard let self, self.isWindowFocused != isFocused else { return }
            self.isWindowFocused = isFocused
            if isFocused { self.registerForNotices() }
        }
    )
    /// Whether the window's chrome holds keyboard focus rather than its
    /// pages: the window is not key, or the address field or the command
    /// palette has focus.
    var chromeOwnsFocus: Bool {
        !isWindowFocused || isAddressEditing || chrome.isCommandPalettePresented
    }
    /// Stored before it is announced, so what shows the width never draws the
    /// one before.
    var sidebarWidthTransaction: BrowserSidebarWidthTransaction {
        get { observed(\.sidebarWidthTransactionStorage, as: \.sidebarWidthTransaction) }
        set {
            let before = sidebarWidthTransactionStorage.persistedWidth
            publish(newValue, into: \.sidebarWidthTransactionStorage, as: \.sidebarWidthTransaction)
            if before != newValue.persistedWidth { reportRoom() }
        }
    }
    @ObservationIgnored private var sidebarWidthTransactionStorage: BrowserSidebarWidthTransaction
    /// How many times a drag met the sidebar's floor; each shakes the
    /// sidebar once.
    var sidebarFloorHits = 0
    /// Live widths stay local until the divider drag commits.
    var splitWidthTransaction = BrowserSplitWidthTransaction(
        persistedFractions: [1]
    )
    /// The window owns the lift so its preview can outlive the source surface.
    let splitCardLift = BrowserSplitCardLiftState()
    /// The window owns a carried extension tile for the same reason.
    let extensionTileLift: BrowserExtensionTileLiftState
    /// This window's extension side panel, if one is open. Transient by
    /// construction: nothing about it reaches the session, disk or sync.
    let extensionSidePanel = BrowserExtensionSidePanelHost()

    // MARK: - Initializers

    init(
        browser: BrowserStore,
        pages: BrowserPagePool,
        chrome: BrowserChromeState,
        spaceAccess: BrowserSpaceAccessController,
        windowState: BrowserWindowStateStore?,
        startupBehavior: StartupBehavior,
        persistedSidebarWidth: CGFloat
    ) {
        self.browser = browser
        extensionTileLift = BrowserExtensionTileLiftState(core: browser.core)
        sidebarInteraction = BrowserSidebarInteractionState.connected(to: browser)
        self.pages = pages
        self.chrome = chrome
        self.spaceAccess = spaceAccess
        self.windowState = windowState
        layoutPersistence = BrowserWindowLayoutPersistence(windowState: windowState)
        self.startupBehavior = startupBehavior
        sidebarWidthTransactionStorage = BrowserSidebarWidthTransaction(persistedWidth: persistedSidebarWidth)
        _ = addressBinding
        _ = isAddressEditingBinding
        _ = isWindowFocusedBinding
        // A sidebar narrower than its layout lets a person drag it, as one
        // kept before the layout changed, widens to that.
        if let floor = sidebarFloor, floor > persistedSidebarWidth {
            sidebarWidthTransactionStorage.restore(persistedWidth: floor)
        }
        registerForNotices()
        browser.followClears(owner: self) { [weak self] offer in self?.offerUndo(offer) }
        layoutSwipe.connect(chrome.spacePagerPresentation) { [weak browser] in browser?.shownSpace?.id }
    }

    private func registerForNotices() {
        BrowserNoticeCenter.shared.register(chrome.notices, windowID: browser.windowID) { [weak self] in
            self?.isWindowFocused == true
        }
    }
}

// MARK: - Lifecycle

extension BrowserRootModel {
    func prepareBrowser() async {
        windowState?.captureSidebar(
            width: Double(sidebarWidth),
            isPresented: chrome.columnVisibility != .detailOnly
        )
        guard !isPrepared, !isPreparingBrowser else { return }
        BrowserNoticeCenter.shared.windowDidShow()
        isPreparingBrowser = true
        defer { isPreparingBrowser = false }

        // Apply the launch choice before yielding to rule-list startup.
        // Once the window accepts input, the user's current selection takes precedence.
        if startupBehavior == .showStartPage {
            browser.presentStartPageForLaunch()
            address = ""
        }
        // After an update, the first window opens the release's notes, in
        // the launch's Start Page when it shows one.
        if let releasePage = await BrowserReleasePage.dueAtLaunch(in: browser) {
            browser.openExternalURL(releasePage.url)
        }
        // Crest's own pages load no web content, so a window opening on one,
        // such as Getting Started after setup, shows it without waiting for
        // the rule lists to compile.
        if !selectedSpaceIsLocked, pages.showsOnlyNativeContent { pages.select() }
        await pages.prepareContentBlocking()
        isPrepared = true
        // Pages opened while the rules compiled were built without them.
        await pages.reconcileContentBlocking()
        synchronizeSelection()
        browser.reopenTabs()
    }

    func reconcilePages() {
        pages.reconcile()
    }

    func hostWindowFocusChanged(_ isFocused: Bool) {
        // Window scenes route native key-window notifications directly. A new
        // root's initial SwiftUI focus value must not claim a shared page.
        guard !pages.publishesPageMetadataCentrally else { return }
        pages.setWindowFocused(isFocused)
    }
}

// MARK: - Page Synchronization

extension BrowserRootModel {
    private var selectedPage: BrowserPage? {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space),
            let assignment = browser.shownTabAssignment
        else { return nil }
        return pages.activePage(matching: assignment)
    }

    var windowTitle: String {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space), let tab = browser.shownTab else {
            return ProductIdentity.name
        }
        return BrowserWindowTitle.resolve(tab: tab, page: selectedPage)
    }

    /// Shows the address the page of the tab the window shows reads in the
    /// core, or its tab's, in the address field, unless the person is editing
    /// it, the Space is locked or no page shows that tab; another window's or
    /// Space's page never replaces what the field holds. While a Peek is open
    /// over the tab, the field shows the Peek's address instead, once it has
    /// one.
    func synchronizePageMetadata() {
        guard !isAddressEditing, !selectedSpaceIsLocked, let page = selectedPage else { return }
        if let peekPage = pages.peekPage {
            guard let url = peekPage.live.displayURL else { return }
            address = url.absoluteString
            return
        }
        address = (page.live.displayURL ?? browser.shownTab?.address)?.absoluteString ?? ""
    }

}

// MARK: - Navigation

extension BrowserRootModel {
    /// Distinguishes Space changes from tab changes, and both from a tab that
    /// joined the split the window shows.
    var selectionSnapshot: BrowserRootSelectionSnapshot {
        BrowserRootSelectionSnapshot(
            tabID: browser.shownTab?.id,
            spaceID: browser.selectedSpaceID,
            cardIDs: browser.shownCards.map(\.id)
        )
    }

    func openNewTab() {
        chrome.openNewTab(isStartPageSelected: browser.shownTab?.surface == .startPage)
    }

    /// Loads what the person typed, which the core resolves by the Space's
    /// address rules. A native Settings or Getting Started tab has no page:
    /// the core gives it the address first, and selection builds its page and
    /// loads it there.
    func submitAddress() {
        let input = address
        if browser.shownTab?.surface.showsPage == false {
            guard browser.navigateSelectedTab(to: input) else { return }
            pages.select()
        } else {
            pages.select()
            guard pages.navigate(to: input) else { return }
        }
        address = (selectedPage?.live.displayURL ?? browser.shownTab?.address)?.absoluteString ?? input
        isAddressEditing = false
        AddressFocusAction.resign(in: pages.presentationWindow)
    }

    func synchronizeAfterSelectionChange() {
        guard isPrepared else { return }
        isAddressEditing = false
        // A split card already on screen may hold the focus of the click
        // that selected it. The Space manager keeps the keys where it put
        // them, such as in the name of a Space it just added.
        if !browser.showsSpaceManager {
            AddressFocusAction.resign(
                in: pages.presentationWindow,
                keepingFocusIn: browser.shownTabAssignment.flatMap(pages.presentedPage(matching:))?.nativeView)
        }
        synchronizeSelection()
    }

    func synchronizeAfterSpaceChange() {
        guard isPrepared else { return }
        isAddressEditing = false
        // The Start Page the window arrived at may already hold the keys, as
        // its field takes them when it shows.
        if !browser.showsSpaceManager,
            !BrowserPlatformCommandPaletteField.Field.holdsKeyboard(in: pages.presentationWindow)
        {
            AddressFocusAction.resign(in: pages.presentationWindow)
        }
        if selectedSpaceIsLocked || !pages.isPresentingSelection() {
            if selectedSpaceIsLocked {
                pages.deactivatePagePresentation()
            } else {
                pages.selectSpace(accessController: spaceAccess)
            }
            showAddressAtOnce(selectedSpaceIsLocked ? "" : browser.shownTab?.url ?? "")
            return
        }
        showAddressAtOnce(browser.shownTab?.url ?? "")
    }

    /// Loads a tab that joined the split the window shows while the window
    /// kept its own tab, as one joined in the Space manager does.
    func synchronizeAfterCardJoined() {
        guard isPrepared, !selectedSpaceIsLocked, !pages.isPresentingSelection() else { return }
        pages.select()
    }

    func synchronizeAfterLockChange() {
        guard isPrepared else { return }
        synchronizeSelection()
    }

    func synchronizeSelection() {
        guard !selectedSpaceIsLocked else {
            pages.deactivatePagePresentation()
            showAddressAtOnce("")
            return
        }
        if browser.shownTab?.surface == .startPage, browser.shownCards.count < 2 {
            pages.leavePagePresentation()
        } else {
            pages.select()
        }
        showAddressAtOnce(browser.shownTab?.url ?? "")
    }

    /// Shows another tab's or Space's address the way browsers switch tabs:
    /// at once. The address band fades in an address a navigation changes,
    /// and that fade, run on every switch, redraws the band each frame for
    /// its whole length.
    private func showAddressAtOnce(_ value: String) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { address = value }
    }

    func handleAuxiliaryMouseAction(
        _ action: BrowserSidebarMouseButtonAction
    ) {
        guard !chrome.spacePagerPresentation.chooseAdjacent(action.spaceDirection),
            browser.selectAdjacentSpace(action.spaceDirection) != nil
        else { return }
        pages.selectSpace(accessController: spaceAccess)
    }
}

// MARK: - Sidebar

extension BrowserRootModel {
    var sidebarPresentation: BrowserSidebarPresentation {
        BrowserSidebarPresentation(
            columnVisibility: chrome.columnVisibility,
            isFloatingSidebarPresented: isFloatingSidebarPresented,
            isPageFullscreen: chrome.revealsSidebarOverFullscreenPage
        )
    }

    func presentFloatingSidebar(reduceMotion: Bool) {
        guard sidebarPresentation != .docked else { return }
        withAnimation(sidebarAnimation(CrestMotion.floatingPane, reduceMotion: reduceMotion)) {
            isFloatingSidebarPresented = true
        }
    }

    /// Presents the floating sidebar for a pointer that reached the window
    /// edge. Leaving the window counts as leaving the sidebar from then on,
    /// even before the pointer first reaches the card sliding in under it.
    func revealFloatingSidebarFromPointer(reduceMotion: Bool) {
        presentFloatingSidebar(reduceMotion: reduceMotion)
        guard sidebarPresentation == .floating else { return }
        isFloatingSidebarRevealedByPointer = true
    }

    /// Floats a hidden sidebar over the page for a moment after a shortcut
    /// moved the window to another Space, when the person asked for that.
    /// Another shortcut while it shows keeps it out longer; a sidebar that is
    /// docked, or that something else brought out, is left as it is. The
    /// pointer passing over it during the hold does not put it away early, and
    /// one resting on it keeps it out afterwards, as usual.
    func revealSidebarForSpaceShortcut(reduceMotion: Bool) {
        guard SidebarSpaceShortcutRevealPreference.isEnabled,
            sidebarPresentation == .collapsed || spaceShortcutSidebarTask != nil
        else { return }
        presentFloatingSidebar(reduceMotion: reduceMotion)
        spaceShortcutSidebarTask?.cancel()
        spaceShortcutSidebarTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: CrestMotion.spaceShortcutSidebarHold)
            guard !Task.isCancelled else { return }
            self.spaceShortcutSidebarTask = nil
            guard self.sidebarPresentation == .floating else { return }
            self.dismissFloatingSidebarIfInteractionAllows(reduceMotion: reduceMotion)
        }
    }

    func dismissFloatingSidebar(reduceMotion: Bool) {
        isFloatingSidebarRevealedByPointer = false
        if sidebarPresentation == .floating {
            chrome.utilityPresentation.dismiss()
        }
        withAnimation(sidebarAnimation(CrestMotion.sidebarRetreat, reduceMotion: reduceMotion)) {
            isFloatingSidebarPresented = false
        }
        isSidebarSurfaceHovered = false
    }

    func sidebarSurfaceHoverChanged(
        _ isHovering: Bool,
        reduceMotion: Bool
    ) {
        isSidebarSurfaceHovered = isHovering
        guard sidebarPresentation == .floating, !isHovering else { return }
        dismissFloatingSidebarIfInteractionAllows(reduceMotion: reduceMotion)
    }

    func sidebarInteractionChanged(
        _ isActive: Bool,
        reduceMotion: Bool
    ) {
        guard !isActive else { return }
        dismissFloatingSidebarIfInteractionAllows(reduceMotion: reduceMotion)
    }

    /// Follows whether the active page shows alone with the sidebar hover area
    /// live. A sidebar floating over the page goes with it, so the shell comes
    /// back as the person left it.
    func fullscreenSidebarRevealChanged(_ reveals: Bool) {
        guard chrome.revealsSidebarOverFullscreenPage != reveals else { return }
        chrome.utilityPresentation.dismiss()
        withTransaction(Transaction(animation: nil)) {
            isFloatingSidebarPresented = false
            chrome.revealsSidebarOverFullscreenPage = reveals
        }
        isSidebarSurfaceHovered = false
    }

    /// A command can put the floating sidebar away without going through
    /// `dismissFloatingSidebar`, and whatever revealed it last no longer applies.
    func floatingSidebarPresentationChanged() {
        guard !isFloatingSidebarPresented else { return }
        isFloatingSidebarRevealedByPointer = false
        endSpaceShortcutSidebarHold()
    }

    func columnVisibilityChanged(reduceMotion: Bool) {
        guard chrome.columnVisibility != .detailOnly else {
            chrome.utilityPresentation.dismiss()
            return
        }
        dismissFloatingSidebar(reduceMotion: reduceMotion)
    }

    private func dismissFloatingSidebarIfInteractionAllows(
        reduceMotion: Bool
    ) {
        // A pointer that jumped from a row into the row's preview card leaves
        // the sidebar before the card reports it, and the card keeps the
        // sidebar out as it would once it does.
        guard spaceShortcutSidebarTask == nil,
            !isSidebarSurfaceHovered,
            !chrome.utilityPresentation.isSidebarInteractionActive,
            !sidebarInteraction.tabPreview.isPointerOnShownCard
        else { return }
        dismissFloatingSidebar(reduceMotion: reduceMotion)
    }

    private func endSpaceShortcutSidebarHold() {
        spaceShortcutSidebarTask?.cancel()
        spaceShortcutSidebarTask = nil
    }
}

// MARK: - Split Layout

extension BrowserRootModel {
    func focusSplitCard(_ tabID: UUID) {
        guard tabID != browser.shownTab?.id,
            presentedSplitMembers.contains(where: { $0.id == tabID })
        else { return }
        browser.selectTab(tabID)
    }
}

// MARK: - Command Palette

extension BrowserRootModel {
    /// Whether this window shows its command palette: one was asked for, and
    /// the selected tab, or the empty selection of an unlocked Space, can act
    /// on it.
    var isCommandPaletteShown: Bool {
        guard chrome.isCommandPalettePresented else { return false }
        if let source = selectedTabAssignment {
            return isPaletteSourceAvailable(source)
        }
        return emptySelectionPaletteActions?.isAvailable == true
    }

    /// The New Tab actions of a selected Space with no tab selected.
    var emptySelectionPaletteActions: BrowserEmptySelectionPaletteActions? {
        guard let space = browser.shownSpace, browser.shownTab == nil else { return nil }
        return BrowserEmptySelectionPaletteActions(
            source: BrowserSpaceRuntimeAssignment(space: space),
            browser: browser,
            accessController: spaceAccess,
            didSelectTab: { [weak self] in
                guard let self else { return }
                self.pages.select()
                self.address = self.browser.shownTab?.url ?? ""
            }
        )
    }

    /// A new tab may stand at the same field, but still owns its own input.
    var editsTopAddress: Bool {
        chrome.isEditingLocation && chrome.holdsPalette(along: .top) && browser.shownTab?.surface != .startPage
            && !browser.showsSpaceManager && isCommandPaletteShown
    }

    /// The in-place editor keeps the field visible throughout.
    func commandPaletteHandoff(reduceMotion: Bool) -> BrowserCommandPaletteHandoff {
        if editsTopAddress { return .neither }
        return .resolve(
            isPaletteShown: isCommandPaletteShown,
            isFieldOnScreen: windowPlan.showsAddressField(sidebarShown: sidebarPresentation.showsSidebar),
            animates: BrowserCommandSurfaceMorph.animatesCommandPalette(reduceMotion: reduceMotion)
        )
    }

    /// The commands this window's palettes offer, the overlay's and every
    /// Start Page's, run by the same routes as the menu bar.
    func paletteRegistry(
        windows: BrowserMacWindows?,
        layoutDirection: LayoutDirection,
        shortcuts: BrowserShortcutStore?,
        settings: BrowserSpaceSettingsPresentationState? = nil
    ) -> BrowserCommandPaletteCommandRegistry {
        commandActions(windows: windows, layoutDirection: layoutDirection)
            .paletteRegistry(shortcuts: shortcuts) { [weak self] destination in
                self?.openPaletteSettings(destination, in: settings) ?? false
            }
    }

    /// The commands this window runs, by the same routes as the menu bar.
    func commandActions(windows: BrowserMacWindows?, layoutDirection: LayoutDirection) -> BrowserCommandActions {
        commandReadings.reading(
            for: BrowserCommandActions(
                browser: browser, pages: pages, chrome: chrome, windows: windows, spaceAccess: spaceAccess,
                targetWindowID: windowID, layoutDirection: layoutDirection))
    }

    /// Opens Settings at `destination`, which `settings` presents.
    func openPaletteSettings(
        _ destination: BrowserSettingsDestination, in settings: BrowserSpaceSettingsPresentationState?
    ) -> Bool {
        guard let space = browser.shownSpace else { return false }
        settings?.present(destination, assignment: BrowserSpaceRuntimeAssignment(space: space))
        browser.openSettings()
        pages.select()
        return true
    }

    func paletteDidCommit() {
        pages.select()
        address = browser.shownTab?.url ?? ""
    }

    /// Opens a palette address in a Quick Window from the live source tab.
    func openPaletteQuickWindow(
        _ url: URL, from source: BrowserTabRuntimeAssignment, fallbackInput: String?, windows: BrowserMacWindows?
    ) -> Bool {
        guard isPaletteSourceAvailable(source), let windows else { return false }
        windows.openQuickWindow(
            BrowserQuickWindowRequest(
                url: url,
                spaceAssignment: BrowserSpaceRuntimeAssignment(spaceID: source.spaceID, profileID: source.profileID),
                targetWindowID: windowID, paletteFallbackInput: fallbackInput))
        return true
    }
}

// MARK: - Animation

extension BrowserRootModel {
    /// `motion`, one of the sidebar's, at the length the person chose for its
    /// slides, or nil where they chose to have it snap or Reduce Motion is on.
    func sidebarAnimation(_ motion: Animation, reduceMotion: Bool) -> Animation? {
        BrowserSidebarSlide.chosen.animation(motion)?.unlessReducingMotion(reduceMotion)
    }
}

extension BrowserRootModel: BrowserWindowRootModel {}

extension BrowserRootModel: BrowserStoreFirstObservable {}
