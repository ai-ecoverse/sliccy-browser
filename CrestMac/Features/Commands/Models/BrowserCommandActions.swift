import AppKit
import SwiftUI

// MARK: - Types

/// The commands of the window a view is in, as its menu bar runs them, with
/// the keys the person set for them.
struct BrowserWindowCommands {
    let actions: BrowserCommandActions
    let shortcuts: BrowserShortcutStore?
    /// Whether the view is part of a Peek, which Close Tab's keys close.
    var isInPeek = false

    // MARK: - Actions - Keys

    /// Whether `command`'s keys, pressed now, would do what a control that
    /// runs it here does. The sidebar's selection takes some keys while it has
    /// the keyboard, and Close Tab closes what stands in front of the shown
    /// tab before the tab.
    @MainActor func keysRun(_ command: BrowserCommand) -> Bool {
        if let shortcut = shortcuts?.shortcut(for: command), actions.sidebarSelectionTakes(shortcut) { return false }
        return command != .closeTabOrWindow || isInPeek || actions.closesShownTab
    }

    /// The keys the row of an AppKit menu that runs `command` shows: those the
    /// person set, while they do what the row does.
    @MainActor func menuKeys(of command: BrowserCommand) -> BrowserShortcut? {
        keysRun(command) ? shortcuts?.shortcut(for: command) : nil
    }
}

extension EnvironmentValues {
    /// The commands of the window a view is in; nil outside a window that
    /// runs them.
    @Entry var browserWindowCommands: BrowserWindowCommands? = nil
}

/// Every command Crest's Mac shell can run, as ordinary methods on a value.
///
/// The menu bar used to own these bodies privately, which meant the command
/// palette could only have reached them by copying them. Naming them here — the
/// same shape `MobileBrowserCommandController` already has on iOS — lets the
/// menu bar and the launcher run one implementation.
@MainActor
struct BrowserCommandActions: BrowserNumberedSelectionPerformer {
    let browser: BrowserStore
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    /// The shell's windows, which the window commands open; nil where no
    /// window can open, such as outside a shell window.
    let windows: BrowserMacWindows?
    var spaceAccess = BrowserSpaceAccessController()
    /// The window a Quick Window should hand its result back to, when the
    /// command was issued from a focused browser window.
    var targetWindowID: UUID?
    /// The page a Quick Window in front shows, which the page commands act on
    /// in place of the browser window's; nil in a browser window.
    var quickWindowPage: BrowserPage?
    /// Whether a person pressed keys for the command, rather than picking it
    /// in a menu, the palette or a button.
    var fromKeys = false
    /// Which way the cards are laid out, for the commands that name a side of
    /// the screen. Only the split-card moves read it; see
    /// `BrowserSplitCardMoveDirection`.
    var layoutDirection: LayoutDirection = CrestPlatformLayout.readsRightToLeft ? .rightToLeft : .leftToRight

    /// The palette's commands and actions in this window. Its settings
    /// pages open through `openSettings`, which the window's Settings
    /// presentation owns.
    func paletteRegistry(
        shortcuts: BrowserShortcutStore?,
        openSettings: @escaping (BrowserSettingsDestination) -> Bool = { _ in false }
    ) -> BrowserCommandPaletteCommandRegistry {
        BrowserCommandPaletteCommandRegistry(
            keyCaps: { shortcuts?.keyCaps(for: $0) ?? [] },
            perform: performFromPalette,
            openSettings: openSettings,
            copy: copy,
            externalApplicationName: externalApplicationName,
            openExternalApplication: openExternalApplication
        )
    }

    /// Whether the page the page commands act on shows a site, whose data
    /// the site commands clear.
    var commandPageShowsSite: Bool {
        commandPage?.live.displayURL?.host()?.isEmpty == false
    }

    /// Clears what the command page's site keeps in `category`, and says how
    /// it went.
    func clearCommandPageSiteData(_ category: BrowsingDataCategory) {
        guard let page = commandPage else { return }
        Task { [chrome] in await page.clearSiteData(category) { chrome.showNotice($0) } }
    }

    /// Copies `text` and says so.
    func copy(_ text: String) {
        chrome.copy(text)
    }

    /// Runs `command` when the window and its page allow it, or when the core's
    /// refusal is what the person should hear, putting an open palette away
    /// first unless the command opens or closes it itself.
    func perform(_ command: BrowserCommand) {
        guard answersKeys(of: command), let action = BrowserMacCommand.of(command) else { return }
        if !command.managesPalette { chrome.dismissCommandPalette() }
        action.run(self, command)
    }

    /// Runs `command` in the core, behind what stands in front of the tab, and
    /// does what the core asks of the window. The window shows the page it
    /// left on screen when `showsPage`.
    func performThroughCore(_ command: BrowserCommand, showsPage: Bool) {
        let shown = browser.sessionRevision
        let asked = browser.perform(
            command, inFront: inFront, direction: layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight,
            fromKeys: fromKeys)
        for action in asked { answer(action) }
        guard showsPage, browser.sessionRevision != shown else { return }
        pages.reconcile()
        pages.select()
    }

    /// Puts away what the core says Close closes: whatever stands in front of
    /// the tab, or the window where only it is left.
    private func answer(_ action: PlatformAction) {
        switch action {
        case .dismissPalette: chrome.dismissCommandPalette()
        case .closePeek: _ = pages.closePeek()
        case .closeSidebarSelection:
            if let request = closingSidebarSelection { browser.perform(.archive, for: request) }
        case .closeHostWindow: closeKeyWindow()
        default: break
        }
    }

    /// What stands in front of the window's tab and takes part in Close, which
    /// the core orders.
    private var inFront: [CommandFront] {
        var fronts: [CommandFront] = []
        if chrome.isCommandPalettePresented { fronts.append(.palette) }
        if pages.hasOpenPeek { fronts.append(.peek) }
        if closingSidebarSelection != nil { fronts.append(.sidebarSelection) }
        return fronts
    }

    /// Runs `command` picked in the palette. The pick puts the palette away
    /// first, so the command acts on the window behind it, as Close Tab
    /// closes the tab rather than only the palette. One the core refuses for a
    /// reason the person should hear, such as a full pinned section, says it.
    func performFromPalette(_ command: BrowserCommand) -> Bool {
        guard answersKeys(of: command) else { return false }
        chrome.dismissCommandPalette()
        perform(command)
        return true
    }

    /// Availability belongs to the same command used by menus and keys: the
    /// core says what the window's contents allow, and the command what the
    /// page and its engine can do. In particular, a disabled split shortcut
    /// must leave text selection alone.
    func canPerform(_ command: BrowserCommand) -> Bool {
        windowAllows(command) && BrowserMacCommand.of(command)?.isAvailable(command, in: self) == true
    }

    /// Whether `command`'s keys do anything now: it can run, or the core's
    /// refusal of it tells the person why it can't, such as a full pinned
    /// section. A menu row for it still stays dimmed.
    func answersKeys(of command: BrowserCommand) -> Bool {
        canPerform(command) || explainsRefusal(of: command)
    }

    private func explainsRefusal(of command: BrowserCommand) -> Bool {
        quickWindowPage == nil && chrome.layoutEditor == nil
            && BrowserMacCommand.of(command)?.explainsRefusal(self) == true
    }

    /// Whether the engine of the page `command` acts on ever runs it, so
    /// that where it can't run now, such as with no page to go back to, that
    /// may pass.
    func engineRuns(_ command: BrowserCommand) -> Bool {
        BrowserMacCommand.of(command)?.isInEngine(command, in: self) == true
    }

    /// Whether a key no command claims may go on to the page in front and its
    /// engine, as an extension's shortcut does: not while the layout editor
    /// covers the window.
    var passesUnclaimedKeys: Bool {
        quickWindowPage != nil || chrome.layoutEditor == nil
    }

    /// Whether what the window shows allows `command`. The core judges a
    /// browser window's contents; a Quick Window shows only its page, so only
    /// the commands on the page run there.
    private func windowAllows(_ command: BrowserCommand) -> Bool {
        // The layout editor covers the window: nothing beneath it runs until
        // it closes, by the same command that opened it.
        if quickWindowPage == nil, chrome.layoutEditor != nil { return command == .customizeLayout }
        guard quickWindowPage != nil else { return browser.allows(command) }
        return BrowserMacCommand.runsOnPageInFront(command)
    }

    /// What the menu bar calls `command` now, when that follows what the
    /// window shows, such as Reader's Show or Hide; nil for its own title.
    func menuTitle(of command: BrowserCommand) -> LocalizedStringResource? {
        BrowserMacCommand.of(command)?.title(self)
    }

    /// What the menu bar calls `command` now: as it follows what the window
    /// shows, or else as the command names itself in menus. A layout's
    /// button that runs it is called the same.
    func currentTitle(of command: BrowserCommand) -> String {
        menuTitle(of: command).map { String(localized: $0) } ?? String(localized: command.menuTitle ?? command.title)
    }

    /// Whether what `command` shows or hides is showing, for a command the
    /// menu bar checks; nil for any other.
    func isOn(_ command: BrowserCommand) -> Bool? {
        BrowserMacCommand.of(command)?.isOn(self)
    }

    /// Shows the stop or Space a numbered selection leads to.
    func select(_ selection: NumberedSelection) {
        let spaceID = browser.selectedSpaceID
        selection.select(on: self)
        if browser.selectedSpaceID != spaceID { showSpaceForShortcut() }
    }

    /// The page the page commands act on: a Quick Window's in front, or else
    /// the one the window's pool names, a Peek open over the active tab or
    /// the tab's own page.
    var commandPage: BrowserPage? {
        quickWindowPage ?? pages.commandPage
    }

    /// The page the window shows: a Quick Window's in front, or else the
    /// active tab's, even under a Peek. Reader, translation, the inspector,
    /// content blocking and engine moves act on it.
    var shownPage: BrowserPage? {
        quickWindowPage ?? pages.activePage
    }

    /// The Space of the page the window shows: a Quick Window's own, or else
    /// the one the browser window shows.
    var shownPageSpace: SpaceModel? {
        guard let page = quickWindowPage else { return browser.shownSpace }
        let assignment = BrowserSpaceRuntimeAssignment(spaceID: page.spaceID, profileID: page.profileID)
        return browser.spaceModel(matching: assignment)
    }

    /// What Reload or Stop does now: stops the page the page commands act on
    /// while it loads, and otherwise loads it again.
    var reloadOrStopCommand: BrowserCommand {
        canPerform(.stopLoading) ? .stopLoading : .reloadPage
    }

    /// Whether the page the page commands act on has loaded a document.
    var hasCommandPage: Bool {
        commandPage?.live.documentURL != nil
    }

    /// Whether the page the page commands act on fills its card, rather than
    /// a developer's viewport, which has a zoom of its own.
    var zoomsWithWindow: Bool {
        commandPage?.developerViewport == nil
    }

    /// The same question as `supportsPageCapability` for the page the page
    /// commands act on.
    func commandPageSupports(_ capability: EngineCapability) -> Bool {
        hasCommandPage && commandPage?.pageEngine.registration.supports(capability) == true
    }

    /// Whether the page the window shows has loaded a document its engine can
    /// do `capability` for.
    func supportsPageCapability(_ capability: EngineCapability) -> Bool {
        shownPage?.live.documentURL != nil && shownPage?.pageEngine.registration.supports(capability) == true
    }

    /// The same question as `supportsPageCapability` for commands that are about
    /// the window rather than the document in it, so they stay available in the
    /// moment before a page exists, when the engine new pages open on answers.
    /// The shown page's own engine answers whenever there is one.
    func supportsEngineCapability(_ capability: EngineCapability) -> Bool {
        shownPage?.pageEngine.registration.supports(capability)
            ?? browser.core.state.defaultEngineSupports(capability)
    }

    /// Where each numbered selection command leads right now, per the core.
    var numberedSelections: [BrowserCommand: NumberedSelection] {
        browser.core.numberedSelections(windowID: browser.windowID)
    }

    // MARK: - Windows

    func openNewTab() {
        chrome.openNewTab(isStartPageSelected: browser.shownTab?.surface == .startPage)
    }

    func openNewWindow() {
        windows?.open(.normal(sourceWindowID: targetWindowID), activation: .key)
    }

    func openBlankWindow() {
        guard !browser.isPrivateBrowsing, let space = browser.shownSpace, !spaceAccess.isLocked(space) else {
            return
        }
        windows?.open(
            .temporary(sourceWindowID: targetWindowID, assignment: BrowserSpaceRuntimeAssignment(space: space)),
            activation: .key)
    }

    func openPrivateWindow() {
        windows?.openPrivateWindow()
    }

    /// Opens a blank Quick Window in the Space this window shows, over the
    /// window, or with `source`, over the window the person is in in that
    /// app, and answers its identity.
    @discardableResult
    func openQuickWindow(over source: BrowserQuickWindowSourceApp? = nil) -> UUID? {
        guard let space = browser.shownSpace else { return nil }
        return windows?.openQuickWindow(
            .empty(spaceAssignment: BrowserSpaceRuntimeAssignment(space: space), targetWindowID: targetWindowID),
            over: source)
    }

    func closeKeyWindow() {
        NSApp.keyWindow?.performClose(nil)
    }

    /// Whether Close Tab, run now, closes the shown tab, with nothing in front
    /// of it to close first and the window left to show others.
    var closesShownTab: Bool {
        guard !chrome.isCommandPalettePresented, pages.peekPage == nil, closingSidebarSelection == nil,
            let tab = browser.shownTab, let space = browser.shownSpace
        else { return false }
        return !browser.closingLeavesOnlyTheWindow(tab.id, in: space.id)
    }

    /// Whether the sidebar's selection has this window's keyboard and does
    /// something of its own with `shortcut`, before any command.
    func sidebarSelectionTakes(_ shortcut: BrowserShortcut) -> Bool {
        BrowserTabSelectionKey.of(shortcut) != nil
            && browser.tabMultiSelection.hasKeyboard(in: pages.presentationWindow)
    }

    /// The tabs selected in the sidebar, while the selection has this window's
    /// keyboard and Close Tab closes them. A Quick Window in front, a page or a
    /// field with the keyboard, and a selection of the shown tab alone leave
    /// the close to the shown tab.
    private var closingSidebarSelection: BrowserCapturedSelection? {
        let selection = browser.tabMultiSelection
        guard let window = pages.presentationWindow, window.isKeyWindow, selection.hasKeyboard(in: window),
            let item = selection.focusedItem, let request = BrowserSidebarSelection.capture(for: item, in: browser),
            request.rootItems != browser.shownTab.map({ [BrowserSelectionItemID.tab($0.id)] })
        else { return nil }
        return request
    }

    // MARK: - Conditions

    /// What the shown page offers for blocking on its site, where its Space blocks.
    var siteContentBlocking: SiteContentBlockingSwitch? {
        SiteContentBlockingSwitch(core: browser.core, spaceID: shownPageSpace?.id, url: shownPage?.live.documentURL)
    }

    var contentBlockingActionTitle: LocalizedStringResource {
        siteContentBlocking?.title ?? "Turn Off Blocking on This Site"
    }

    /// The engines the shown page can move to: every registered engine but
    /// its own, so the choice is there before any page opens on the others.
    var pageEngineMoves: [EngineKind] {
        shownPage?.corePage.otherEngines ?? []
    }

    // MARK: - Chrome

    /// Whether the window's layout has a sidebar to show or hide.
    var layoutHasSidebar: Bool {
        BrowserLayoutPlan(browser.core.state.deviceLayout).primary != nil
    }

    func togglePageOnly() {
        chrome.togglePageOnly()
    }

    func toggleSidebar() {
        if chrome.columnVisibility == .detailOnly {
            chrome.showSidebar()
        } else {
            chrome.hideSidebar()
        }
    }

    /// What toggling the sidebar does now, which names it: docks a sidebar
    /// put away or floating, and hides one beside the page.
    var sidebarToggleAction: BrowserSidebarToggleAction {
        chrome.columnVisibility == .detailOnly ? .dock : .hide
    }

    /// Opens Settings in the Space this window shows.
    func openSettings() {
        if browser.showsSpaceManager { browser.presentSpaceManager(false) }
        guard browser.openSettings() != nil else { return }
        pages.select()
    }

    /// Whether the Library shows `surface` now, which the menu bar checks
    /// and a layout's button for it marks.
    func showsUtility(_ surface: BrowserUtilitySurface) -> Bool {
        chrome.utilityPresentation.surface == surface
    }

    /// Edits the shown tab's address, or puts the editor away when it is
    /// already showing, as pressing its keys again does. A locked Space's
    /// address stays its own.
    func openLocation() {
        if let space = browser.shownSpace, spaceAccess.isLocked(space) { return }
        chrome.toggleLocation(browser.shownTab?.url ?? "")
    }

    /// Opens local documents as ordinary tabs in the Space on screen.
    ///
    /// The archive entry follows the active page's engine, not the platform: a
    /// panel offering a `.webarchive` to Chromium would be offering a document
    /// the engine cannot read.
    func openFile() {
        guard let space = browser.shownSpace else { return }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        let format = pages.activePage?.pageEngine.registration.archiveFormat ?? .registered
        let actions = self
        Task { @MainActor in
            let panel = NSOpenPanel()
            panel.allowedContentTypes = format.openableContentTypes
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.title = String(localized: "Open File")
            panel.prompt = String(localized: "Open")
            let response: NSApplication.ModalResponse
            if let window = NSApp.keyWindow {
                response = await panel.beginSheetModal(for: window)
            } else {
                response = panel.runModal()
            }
            guard response == .OK else { return }
            actions.openLocalDocuments(panel.urls, in: assignment)
        }
    }

    func openLocalDocuments(
        _ urls: [URL],
        in assignment: BrowserSpaceRuntimeAssignment
    ) {
        var selected: URL?
        for url in urls where ExternalLocalDocument.accepts(url) {
            guard browser.openNewTab(url: url, matching: assignment) != nil else { continue }
            selected = url
        }
        guard let selected else { return }
        pages.select()
        pages.load(selected)
        chrome.dismissCommandPalette()
    }

    // MARK: - Page

    /// Moves the shown page to `engine`, which loads what it showed there.
    func movePage(to engine: EngineKind) {
        shownPage?.corePage.move(to: engine)
    }

    /// Translates the whole shown page, which its translation toolbar then
    /// follows.
    func translatePage() {
        shownPage?.translation.present()
    }

    /// Shares the command page's link, its sheet coming out of `anchor`
    /// toward `edge`, or out of the page where nothing anchors it, as from
    /// the menu bar.
    func sharePage(from anchor: NSView? = nil, edge: NSRectEdge = .minY) {
        commandPage?.sharePage(from: anchor, edge: edge)
    }

    func copyPageLink() {
        guard commandPage?.copyPageLink() == true else { return }
        chrome.showURLCopiedFeedback()
    }

    func copyPageLinkAsMarkdown() {
        guard commandPage?.copyPageLinkAsMarkdown() == true else { return }
        chrome.showURLCopiedFeedback()
    }

    /// Copies the title of the page the page commands act on.
    func copyPageTitle() {
        guard let title = commandPage?.live.title, !title.isEmpty else { return }
        chrome.copy(title)
    }

    /// Opens the Site Controls of the page the page commands act on.
    func showSiteControls() {
        guard let page = commandPage else { return }
        chrome.requestSiteControls(for: page)
    }

    /// Opens the Site Controls of the page the page commands act on, on its
    /// QR code.
    func showPageQRCode() {
        guard let page = commandPage else { return }
        chrome.requestSiteControls(.qrCode, for: page)
    }

    /// Opens the address of the page the page commands act on in private
    /// browsing.
    func openPageInPrivateWindow() {
        guard let url = commandPage?.live.documentURL else { return }
        windows?.openInPrivateWindow(url)
    }

    /// Turns blocking off, or on again, for the site of the page the window
    /// shows, in its Space, and reloads the page so the change shows.
    func toggleContentBlocking() {
        guard let toggle = siteContentBlocking, (try? browser.core.send(toggle.intent)) != nil else { return }
        Task {
            await pages.reconcileContentBlocking()
            reload(quickWindowPage, with: .standard)
        }
    }

    /// Starts the element picker in the page the window shows.
    func blockElement() {
        guard let page = commandPage else { return }
        Task { await page.pickElementToBlock() }
    }

    /// What the person blocked on the site of the page the window shows.
    var commandPageBlockedElements: BrowserBlockedElements {
        BrowserBlockedElements(
            core: browser.core, pageURL: commandPage?.live.displayURL, engine: commandPage?.corePage.state?.engine)
    }

    /// Shows again what the person blocked on the site of the page the window
    /// shows, reloading the page once its engine's filters are without it.
    func showBlockedElements() {
        let elements = commandPageBlockedElements
        Task {
            await elements.show(refresh: { await pages.reloadContentBlocking() }, reload: { reload(.standard) })
        }
    }

    func zoomIn() {
        guard let page = commandPage, page.zoomIn() else { return }
        chrome.showPageZoomFeedback(page.pageZoom.pageZoomPercentage)
    }

    func zoomOut() {
        guard let page = commandPage, page.zoomOut() else { return }
        chrome.showPageZoomFeedback(page.pageZoom.pageZoomPercentage)
    }

    func resetZoom() {
        guard let page = commandPage, page.resetZoom() else { return }
        chrome.showPageZoomFeedback(page.pageZoom.pageZoomPercentage)
    }

    /// Reloads a Quick Window's page in front or a Peek open over the active
    /// tab, or else the tab, which the pool brings back when its page went.
    func reload(_ mode: BrowserPageReloadMode) {
        reload(quickWindowPage ?? pages.peekPage, with: mode)
    }

    /// Reloads `page`, or the tab the window shows when there is none.
    private func reload(_ page: BrowserPage?, with mode: BrowserPageReloadMode) {
        if let page {
            page.performReload(mode)
        } else {
            pages.reload(mode)
        }
    }

    // MARK: - Tabs

    /// Whether the tab this window shows is open and the window's pinned
    /// tabs have no room for it, so the command to pin it says so.
    var pinsAreFullForShownTab: Bool {
        guard let tab = browser.shownTab, tab.placement != .pinned else { return false }
        return browser.windowModel.map { $0.pinnedRoom < 1 } == true
    }

    /// Pins or unpins the tab this window shows, and tells the person why
    /// the core refused it, such as a full pinned section.
    func toggleSelectedTabPinned() {
        guard let tab = browser.shownTab else { return }
        do throws(Rejection) {
            guard try browser.togglePin(tab.id) else { return }
        } catch {
            BrowserNoticeCenter.shared.post(.failure(error.explanation))
            return
        }
        pages.select()
    }

    /// Sends the pinned or saved tab this window shows back to the address it
    /// was saved at, as the sidebar's Return to Saved URL does.
    func returnSelectedTabToSavedAddress() {
        guard let assignment = browser.shownTabAssignment else { return }
        BrowserSavedLocationRestoreAction(
            browser: browser, pages: pages, spaceAccess: spaceAccess,
            show: { [browser, pages] assignment in
                browser.selectTab(assignment.tabID)
                pages.select()
                return pages.activePage(matching: assignment)
            }
        ).perform(assignment)
    }

    /// Whether the Space this window shows is unlocked and has a folder open.
    var canCollapseAllFolders: Bool {
        browser.canCollapseShownSpaceFolders(accessController: spaceAccess)
    }

    /// Collapses every open folder of the Space this window shows, with the
    /// sidebar's disclosure motion.
    func collapseAllFolders() {
        CrestMotion.perform(.disclosure) {
            performThroughCore(.collapseAllFolders, showsPage: false)
        }
    }

    /// Shows the tab or split a held Most Recent Tab shortcut chose.
    func selectRecentTab(_ item: RecentTabItem) {
        guard browser.showRecentTab(item) else { return }
        pages.select()
    }

    /// Shows the tab a numbered command leads to, in the Space this window shows.
    func selectTab(_ tabID: UUID?, in spaceID: UUID) {
        guard let tabID, spaceID == browser.selectedSpaceID else { return }
        browser.revealTab(tabID, in: spaceID)
        pages.select()
    }

    // MARK: - Split View

    /// The cards the content area is presenting right now, focused member
    /// included. One element means the selection is an ordinary tab.
    var presentedSplitMembers: [TabStateModel] {
        browser.shownCards
    }

    /// The on-screen direction resolved against this shell's layout, so a menu
    /// item and the palette ask the same question the same way.
    func canMoveFocusedSplitCard(
        _ direction: BrowserSplitCardMoveDirection
    ) -> Bool {
        canMoveFocusedSplitCard(
            offset: direction.memberOffset(layoutDirection: layoutDirection)
        )
    }

    /// Whether the focused card has anywhere to go `offset` slots along.
    func canMoveFocusedSplitCard(offset: Int) -> Bool {
        guard let space = browser.shownSpace,
            let selectedTabID = browser.selectedTabID(in: space.id)
        else { return false }
        return browser.canMoveSplitMember(
            selectedTabID,
            by: offset,
            matching: BrowserSpaceRuntimeAssignment(space: space)
        )
    }

    // MARK: - Spaces

    /// Lays every Space out over the window as the Space manager, or closes
    /// it while it shows.
    func showSpaceManager() {
        browser.presentSpaceManager(!browser.showsSpaceManager)
    }

    func toggleLayoutEditor() {
        if browser.showsSpaceManager { browser.presentSpaceManager(false) }
        // A site's request keeps the place it asks from: the editor would
        // cover it.
        if chrome.layoutEditor == nil, pages.pendingPermissionRequestID != nil {
            chrome.showNotice(.layoutWaitsOnPermission)
            return
        }
        chrome.toggleLayoutEditor(with: browser.core)
    }

    func selectPreviousSpace() {
        selectAdjacentSpace(.previous)
    }

    func selectNextSpace() {
        selectAdjacentSpace(.next)
    }

    /// The sidebar's pager slides first where it shows, and selects the Space
    /// once the slide lands, so the slide doesn't wait for the window to lay
    /// the Space out.
    func selectAdjacentSpace(_ direction: AdjacentDirection) {
        if !chrome.spacePagerPresentation.chooseAdjacent(direction) {
            guard browser.selectAdjacentSpace(direction) != nil else { return }
            pages.selectSpace(accessController: spaceAccess)
        }
        showSpaceForShortcut()
    }

    /// Lets a hidden sidebar show the Space that keys moved the window to. A
    /// Space picked in a menu or the palette leaves the sidebar hidden.
    private func showSpaceForShortcut() {
        guard fromKeys else { return }
        chrome.requestSpaceShortcutSidebar()
    }

    func selectSpace(_ spaceID: UUID) {
        guard !chrome.spacePagerPresentation.choose(spaceID) else { return }
        let previousSpaceID = browser.selectedSpaceID
        browser.selectSpace(spaceID)
        guard browser.selectedSpaceID != previousSpaceID else { return }
        pages.selectSpace(accessController: spaceAccess)
    }
}
