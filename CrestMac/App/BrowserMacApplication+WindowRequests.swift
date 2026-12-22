import AppKit

/// What the shell and the engine adapter ask of a window by its identity in
/// the core, which runs the same store, page and window operations Crest's own
/// menus, Settings presentation and external-link handling run, so no adapter
/// edits the session, and the flush a quit waits for. Space selection stays
/// the window's own presentation state, changed the way the Space switcher
/// changes it.
extension BrowserMacApplication {
    // MARK: - Types

    /// The stores one window presents.
    private struct HostWindow {
        let browser: BrowserStore
        let pages: BrowserPagePool
        let chrome: BrowserChromeState
        let settings: BrowserSpaceSettingsPresentationState
        let windowState: BrowserWindowStateStore?
    }

    // MARK: - Actions - Spaces

    /// Shows `spaceID` in the window `window`.
    func selectSpace(_ spaceID: UUID, in window: UUID) {
        hostWindow(window)?.browser.selectSpace(spaceID)
    }

    // MARK: - Actions - Tabs

    /// Shows `space` in `window` and opens `url` there as its selected tab.
    @discardableResult
    func openTab(_ url: URL, in space: BrowserSpaceRuntimeAssignment, window: UUID) -> Bool {
        guard let host = hostWindow(window), let target = host.browser.spaceModel(matching: space),
            !spaceAccess.isLocked(target)
        else { return false }
        uncover(host)
        host.browser.selectSpace(target.id)
        guard host.browser.openNewTab(url: url, matching: space) != nil else { return false }
        host.pages.select()
        return true
    }

    /// Opens a link another app sent in `space`, in `window`.
    @discardableResult
    func openExternalLink(_ url: URL, in space: BrowserSpaceRuntimeAssignment, window: UUID) -> Bool {
        guard let host = hostWindow(window), host.browser.openNewTab(url: url, matching: space) != nil
        else { return false }
        uncover(host)
        host.pages.select()
        host.pages.load(url)
        host.chrome.dismissCommandPalette()
        return true
    }

    func openSettings(in window: UUID) {
        guard let host = hostWindow(window) else { return }
        uncover(host)
        host.browser.openSettings()
        host.pages.select()
    }

    /// Opens Settings on the Extensions pane for `space`.
    func openExtensionSettings(for space: BrowserSpaceRuntimeAssignment, in window: UUID) {
        openSettings(.extensions, for: space, in: window)
    }

    /// Opens Settings at `destination` for `space`, in `window`.
    func openSettings(
        _ destination: BrowserSettingsDestination, for space: BrowserSpaceRuntimeAssignment, in window: UUID
    ) {
        guard let host = hostWindow(window) else { return }
        host.settings.present(destination, assignment: space)
        uncover(host)
        host.browser.openSettings()
        host.pages.select()
    }

    /// Closes the Space manager over the window, which would cover the page a
    /// request shows.
    private func uncover(_ host: HostWindow) {
        guard host.browser.showsSpaceManager else { return }
        host.browser.presentSpaceManager(false)
    }

    func openPictureInPictureSettings(from source: BrowserPage?, in sourceWindow: NSWindow?) {
        let pools = [privatePages] + windowCoordinator.openWindowPages
        let sourceWindowID = sourceWindow.flatMap { window in
            pools.first { $0.presentationWindow === window }?.windowID
        }
        let preferredWindowIDs = [source?.host?.windowID, sourceWindowID].compactMap { $0 }
        for id in preferredWindowIDs + stackedWindowIDs {
            guard let host = hostWindow(id), let window = host.pages.presentationWindow,
                let space = host.browser.shownSpace
            else { continue }
            host.settings.present(
                BrowserSettingsDestinationRequest(
                    destination: .general, section: .pictureInPicture,
                    pictureInPicturePreviewSpace: source.map {
                        BrowserSpaceRuntimeAssignment(spaceID: $0.spaceID, profileID: $0.profileID)
                    }),
                assignment: BrowserSpaceRuntimeAssignment(space: space))
            host.browser.openSettings()
            host.pages.select()
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
    }

    func openGettingStarted(in window: UUID) {
        guard let host = hostWindow(window) else { return }
        host.browser.openGettingStarted()
        host.pages.select()
    }

    // MARK: - Actions - Windows

    /// The front window over `space`'s workspace, or nil with none open.
    /// Agents and DevTools clients act in it and size the pages they render
    /// by it.
    func frontWindow(over space: SpaceModel) -> BrowserMacWindowModel? {
        normalWindows(over: space).first
    }

    /// The size a page a window hasn't shown renders at for agents and
    /// DevTools clients: the front window's over `space`, or a usual
    /// window's with none open.
    func renderingSize(over space: SpaceModel) -> CGSize {
        frontWindow(over: space)?.pages.presentationWindow?.contentLayoutRect.size ?? CGSize(width: 1280, height: 800)
    }

    /// Includes open models whose native views have not attached yet, after windows AppKit can already stack.
    private func normalWindows(over space: SpaceModel) -> [BrowserMacWindowModel] {
        let stacked = stackedWindowIDs
        let pending = windowCoordinator.openWindowPages.map(\.windowID).filter { !stacked.contains($0) }
        return (stacked + pending).compactMap { windowCoordinator.existingModel(for: $0) }
            .filter { !$0.isTemporary && $0.browser.spaceModel(space.id) != nil }
    }

    // MARK: - Actions - Lifecycle

    /// Returns once every edit the app accepted is on disk and staged for
    /// sync and every window's resident page state is written, or once a few
    /// seconds have passed. Quitting waits for it.
    func flushPendingPersistenceBeforeQuit() async {
        // Private and temporary windows keep nothing, and every other window
        // shares the persistent session, so one flush covers the edits of all.
        let pools = [pages] + windowCoordinator.openWindowPages
        // Reading each resident page's session state has to happen while the
        // pages are still resident.
        for pool in pools { pool.archiveResidentTabStates() }
        await BrowserPersistenceFlush().run { [browser] in
            await browser.flushPendingSyncPersistenceUntilSettled()
            for pool in pools { await pool.flushPendingTabStateWrites() }
        }
    }

    /// Starts saving every edit the app accepted as the Mac goes to sleep,
    /// since its battery may run out before it wakes. Asking the core what is
    /// unsaved has it write that at once, on a thread of its own.
    func savePendingEditsBeforeSleep() {
        _ = try? browser.core.query(PendingSave())
    }

    // MARK: - Mutators

    private func hostWindow(_ id: UUID) -> HostWindow? {
        if id == privatePages.windowID {
            return HostWindow(
                browser: privateBrowser, pages: privatePages, chrome: privateChrome,
                settings: spaceSettingsPresentation, windowState: nil)
        }
        guard let model = windowCoordinator.existingModel(for: id) else { return nil }
        return HostWindow(
            browser: model.browser, pages: model.pages, chrome: model.chrome,
            settings: model.spaceSettingsPresentation, windowState: model.windowState)
    }
}
