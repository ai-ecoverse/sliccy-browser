import AppKit

/// Does in a browser window what the core asks of it. What a window without
/// tabs of its own does another way, its own performer says instead: see
/// `BrowserMacQuickWindowActionPerformer` and
/// `BrowserMacApplicationActionPerformer`.
@MainActor
class BrowserMacActionPerformer: ApplePlatformActionPerformer {
    // MARK: - Variables

    let browser: BrowserStore
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    /// The shell's windows, which the ones the core asks for open among; nil
    /// where no window can open, such as in a test.
    private(set) weak var windows: BrowserMacWindows?
    let spaceAccess: BrowserSpaceAccessController

    /// The page the window shows, even under a Peek.
    var shownPage: BrowserPage? { pages.activePage }

    /// The window the performer works in.
    var nativeWindow: NSWindow? { pages.presentationWindow }

    /// The window a new one is a copy of, and a Quick Window it opens hands its
    /// page back to.
    var sourceWindowID: UUID? { browser.windowID }

    // MARK: - Initializers

    init(
        browser: BrowserStore, pages: BrowserPagePool, chrome: BrowserChromeState, windows: BrowserMacWindows?,
        spaceAccess: BrowserSpaceAccessController
    ) {
        self.browser = browser
        self.pages = pages
        self.chrome = chrome
        self.windows = windows
        self.spaceAccess = spaceAccess
    }

    // MARK: - Actions - Lookup

    func page(_ id: UUID) -> BrowserPage? {
        pages.livePages.first { $0.corePage.id == id }
    }

    /// The Space `id` names, or else the one the window shows, unless a lock
    /// keeps it.
    func unlockedSpace(_ id: UUID?) -> SpaceModel? {
        guard let space = id.flatMap { browser.spaceModel($0) } ?? browser.shownSpace, !spaceAccess.isLocked(space)
        else {
            return nil
        }
        return space
    }

    // MARK: - Actions - Windows

    /// The new window copies the one it opens from, which shows the Space.
    func openNormalWindow(_ value: OpenNormalWindow) {
        windows?.open(.normal(sourceWindowID: sourceWindowID), activation: .key)
    }

    func openBlankWindow(_ value: OpenBlankWindow) {
        guard let space = unlockedSpace(value.spaceID) else { return }
        windows?.open(
            .temporary(sourceWindowID: sourceWindowID, assignment: BrowserSpaceRuntimeAssignment(space: space)),
            activation: .key)
    }

    func openQuickWindow(_ value: OpenQuickWindow) {
        guard let space = value.spaceID.flatMap { browser.spaceModel($0) } ?? browser.shownSpace else { return }
        openQuickWindow(value, in: BrowserSpaceRuntimeAssignment(space: space), handingBackTo: sourceWindowID)
    }

    /// Opens a Quick Window in `assignment` on the link `value` names, or an
    /// empty one, which hands its page back to the window `targetWindowID`.
    final func openQuickWindow(
        _ value: OpenQuickWindow, in assignment: BrowserSpaceRuntimeAssignment, handingBackTo targetWindowID: UUID?
    ) {
        guard let url = value.initialURL.flatMap(URL.init(string:)), ExternalWebLink.accepts(url) else {
            windows?.openQuickWindow(.empty(spaceAssignment: assignment, targetWindowID: targetWindowID))
            return
        }
        windows?.openQuickWindow(
            BrowserQuickWindowRequest(url: url, spaceAssignment: assignment, targetWindowID: targetWindowID))
    }

    func openPrivateWindow(_ value: OpenPrivateWindow) {
        if let url = value.initialURL.flatMap(URL.init(string:)) {
            windows?.openInPrivateWindow(url)
        } else {
            windows?.openPrivateWindow()
        }
    }

    /// Closes the window as its own Close button does, which asks its pages.
    func closeHostWindow(_ value: CloseHostWindow) {
        nativeWindow?.performClose(nil)
    }

    // MARK: - Actions - Palette

    func openNewTabPalette(_ value: OpenNewTabPalette) {
        chrome.openNewTab(isStartPageSelected: browser.shownTab?.surface == .startPage)
    }

    /// Edits the shown tab's address, or puts the editor away when it is
    /// already showing, as pressing its keys again does. A locked Space's
    /// address stays its own.
    func openLocationPalette(_ value: OpenLocationPalette) {
        if let space = browser.shownSpace, spaceAccess.isLocked(space) { return }
        chrome.editLocation(value.initialAddress ?? "")
    }

    func dismissPalette(_ value: DismissPalette) {
        chrome.dismissCommandPalette()
    }

    /// Opens local documents as ordinary tabs in the Space on screen.
    ///
    /// The archive entry follows the active page's engine, not the platform: a
    /// panel offering a `.webarchive` to Chromium would be offering a document
    /// the engine cannot read.
    func openLocalFile(_ value: OpenLocalFile) {
        guard let space = browser.shownSpace else { return }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        let format = pages.activePage?.pageEngine.registration.archiveFormat ?? .registered
        let window = nativeWindow
        Task { [pages, chrome] in
            let panel = NSOpenPanel()
            panel.allowedContentTypes = format.openableContentTypes
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.title = String(localized: "Open File")
            panel.prompt = String(localized: "Open")
            let response = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
            guard response == .OK, pages.openLocalDocuments(panel.urls, in: assignment) else { return }
            chrome.dismissCommandPalette()
        }
    }

    // MARK: - Actions - In front of the tab

    func closePeek(_ value: ClosePeek) {
        _ = pages.closePeek()
    }

    func closeSidebarSelection(_ value: CloseSidebarSelection) {
        guard let request = pages.closingSidebarSelection else { return }
        browser.perform(.archive, for: request)
    }

    // MARK: - Actions - Chrome

    func toggleSidebar(_ value: ToggleSidebar) {
        if chrome.columnVisibility == .detailOnly { chrome.showSidebar() } else { chrome.hideSidebar() }
    }

    func togglePageOnly(_ value: TogglePageOnly) {
        chrome.togglePageOnly()
    }

    func toggleLibrary(_ value: ToggleLibrary) {
        chrome.utilityPresentation.toggleLibrary()
    }

    func toggleUtility(_ value: ToggleUtility) {
        guard let surface = BrowserUtilitySurface.of(value.surface) else { return }
        chrome.toggleUtility(surface)
    }

    func presentUtility(_ value: PresentUtility) {
        guard let surface = BrowserUtilitySurface.of(value.surface) else { return }
        chrome.presentUtility(surface)
    }

    func showSpaceForShortcut(_ value: ShowSpaceForShortcut) {
        chrome.requestSpaceShortcutSidebar()
    }

    /// Lays the layout editor over the window, or takes it away while it
    /// shows. A site's request keeps the place it asks from, which the editor
    /// would cover.
    func presentLayoutEditor(_ value: PresentLayoutEditor) {
        leaveSpaceManager()
        guard chrome.layoutEditor != nil || pages.pendingPermissionRequestID == nil else {
            return show(.layoutWaitsOnPermission)
        }
        chrome.toggleLayoutEditor(with: browser.core)
    }

    /// Opens Settings in the Space the window shows.
    func openSettings(_ value: OpenSettings) {
        leaveSpaceManager()
        guard browser.openSettings() != nil else { return }
        pages.select()
    }

    /// Opens Getting Started in the Space the window shows.
    func openGettingStarted(_ value: OpenGettingStarted) {
        leaveSpaceManager()
        guard browser.openGettingStarted() != nil else { return }
        pages.select()
    }

    /// The standard About panel, crediting the engine that owns the process.
    func showAbout(_ value: ShowAbout) {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: ProductIdentity.name,
            .applicationVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                ?? "",
            .applicationIcon: NSApp.applicationIconImage as Any,
        ]
        if let credits = windows?.engineCredits { options[.credits] = NSAttributedString(string: credits) }
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    func checkForUpdates(_ value: CheckForUpdates) {
        windows?.checkForUpdates()
    }

    /// The Space manager covers what the window shows next.
    private func leaveSpaceManager() {
        if browser.showsSpaceManager { browser.presentSpaceManager(false) }
    }

    // MARK: - Actions - Library

    func showRestoredTab(_ value: ShowRestoredTab) {
        guard browser.selectedSpaceID == value.spaceID else { return }
        browser.selectTab(value.tabID)
        pages.select()
    }

    func openDownload(_ id: UUID, in destination: DownloadDestination) {
        guard let download = pages.downloadCenter.item(id), download.phase.isComplete, let url = download.destinationURL
        else { return }
        destination.send(url, to: BrowserWorkspaceFileOpener())
    }

    // MARK: - Actions - Page

    /// Shows the tab again, whose page comes back at where it was.
    func reloadHostTab(_ value: ReloadHostTab) {
        guard browser.shownTab?.id == value.tabID, browser.selectedSpaceID == value.spaceID else { return }
        pages.reload(.standard)
    }

    /// Sends the pinned or saved tab back to the address it was saved at,
    /// showing it.
    func returnHostTabToSavedAddress(_ value: ReturnHostTabToSavedAddress) {
        guard let space = browser.spaceModel(value.spaceID) else { return }
        BrowserSavedLocationRestoreAction(
            browser: browser, pages: pages, spaceAccess: spaceAccess,
            show: { [browser, pages] assignment in
                browser.selectTab(assignment.tabID)
                pages.select()
                return pages.activePage(matching: assignment)
            }
        ).perform(BrowserTabRuntimeAssignment(tabID: value.tabID, in: BrowserSpaceRuntimeAssignment(space: space)))
    }

    /// Find goes to the Library's search while that list shows, and to the
    /// page otherwise.
    func presentFindInPage(_ value: PresentFindInPage) {
        if chrome.showsUtilitySearch, unlockedSpace(nil) != nil {
            chrome.utilityPresentation.focusSearch()
        } else {
            value.pageID.flatMap { page($0) }?.presentFind()
        }
    }

    func findNextInPage(_ value: FindNextInPage) {
        value.pageID.flatMap { page($0) }?.findAgain(.forward)
    }

    func findPreviousInPage(_ value: FindPreviousInPage) {
        value.pageID.flatMap { page($0) }?.findAgain(.backward)
    }

    /// Translates the whole page, which its translation toolbar then follows.
    func translateHostPage(_ value: TranslateHostPage) {
        page(value.pageID)?.translation.present()
    }

    func toggleTranslationToolbar(_ value: ToggleTranslationToolbar) {
        guard let shownPage, !shownPage.readerModeState.isActive else { return }
        shownPage.translation.toggleToolbarVisibility()
    }

    func toggleDeveloperToolbar(_ value: ToggleDeveloperToolbar) {
        guard let page = page(value.pageID) else { return }
        page.setDeveloperToolbarVisible(!page.isDeveloperModeEnabled)
    }

    func showWebInspector(_ value: ShowWebInspector) {
        page(value.pageID)?.showWebInspector()
    }

    func showWebInspectorPanel(_ value: ShowWebInspectorPanel) {
        page(value.pageID)?.toggleDeveloperPanel(value.panel)
    }

    func selectDeveloperViewport(_ value: SelectDeveloperViewport) {
        page(value.pageID)?.showViewport(value.preset)
    }

    func copyFullPageCapture(_ value: CopyFullPageCapture) {
        page(value.pageID)?.copyFullPageCapture()
    }

    func savePortraitCapture(_ value: SavePortraitCapture) {
        page(value.pageID)?.savePortraitCapture(width: value.width)
    }

    func togglePageCapture(_ value: TogglePageCapture) {
        page(value.pageID)?.toggleRegionCapture()
    }

    func exportPageAsPdf(_ value: ExportPageAsPdf) {
        page(value.pageID)?.exportPDF()
    }

    func savePageAsWebArchive(_ value: SavePageAsWebArchive) {
        page(value.pageID)?.exportWebArchive()
    }

    func printHostPage(_ value: PrintHostPage) {
        page(value.pageID)?.printPage()
    }

    /// The sheet comes out of the button that asked, or out of the page where
    /// none did, as from the menu bar.
    func shareHostPage(_ value: ShareHostPage) {
        let origin = chrome.commandOrigin
        page(value.pageID)?.sharePage(from: origin?.view, edge: origin?.openingRectEdge ?? .minY)
    }

    // MARK: - Actions - Site Controls

    func presentSiteControls(_ value: PresentSiteControls) {
        showSiteControls(nil, of: value.pageID)
    }

    func showPageQrCode(_ value: ShowPageQrCode) {
        showSiteControls(.qrCode, of: value.pageID)
    }

    func presentExtensions(_ value: PresentExtensions) {
        showSiteControls(.extensions, of: value.pageID)
    }

    private func showSiteControls(_ destination: SiteControlsPage?, of pageID: UUID) {
        guard let page = page(pageID) else { return }
        chrome.requestSiteControls(destination, for: page)
    }

    /// Opens the next extension's popup over the page in front, or over the
    /// window when it shows no page, or closes the popup after the last.
    func openNextExtension(_ value: OpenNextExtension) {
        openNextExtension(in: unlockedSpace(nil), page: pages.commandPage)
    }

    final func openNextExtension(in space: SpaceModel?, page: BrowserPage?) {
        guard let space else { return }
        windows?.engineHost.openNextExtension(in: space, page: page, window: nativeWindow)
    }

    // MARK: - Actions - Extensions

    func confirmRemoveExtension(_ value: ConfirmRemoveExtension) {
        windows?.engineHost.extensionMenuAnswers?.confirmRemoval(of: value.extensionID, spaceID: value.spaceID)
    }

    func openExtensionSidePanel(_ value: OpenExtensionSidePanel) {
        windows?.engineHost.extensionMenuAnswers?.openMenuSidePanel()
    }

    func closeExtensionSidePanel(_ value: CloseExtensionSidePanel) {
        windows?.engineHost.extensionMenuAnswers?.closeMenuSidePanel()
    }

    /// The extension views follow the core's own record.
    func refreshExtensionActions(_ value: RefreshExtensionActions) {}

    // MARK: - Actions - Clipboard and notices

    func copyPlainText(_ value: CopyPlainText) {
        chrome.copy(value.text)
    }

    func show(_ notice: BrowserNotice) {
        chrome.showNotice(notice)
    }
}

// MARK: - Actions - Never asked of the Mac

// The iPhone and iPad have these.
extension BrowserMacActionPerformer {
    func addPageToHomeScreen(_ value: AddPageToHomeScreen) { neverAsked(value) }
    func closePrivateBrowsing(_ value: ClosePrivateBrowsing) { neverAsked(value) }
    func hideCompactToolbar(_ value: HideCompactToolbar) { neverAsked(value) }
}
