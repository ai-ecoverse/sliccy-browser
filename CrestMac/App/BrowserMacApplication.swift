import SwiftUI
import UserNotifications

/// The application's services, which the Mac shell runs for whichever
/// engine's product owns the process, and the window content every product
/// shows.
@MainActor
final class BrowserMacApplication {
    let hostedNotificationCenter: BrowserHostedWebNotificationSystemCenter
    let browser: BrowserStore
    let cloudSync: BrowserCloudSyncController
    /// Keeps the filter lists content blocking uses up to date.
    let filterLists: BrowserFilterListUpdater
    let onboardingProgress: BrowserOnboardingProgressStore
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    let windowCoordinator: BrowserMacWindowCoordinator
    private let pictureInPictureActivity: BrowserMacPictureInPictureActivity
    let privateBrowser: BrowserStore
    let privatePages: BrowserPagePool
    let privateChrome: BrowserChromeState
    let privateTransientBrowsing: BrowserTransientBrowsingCoordinator
    let spaceAccess: BrowserSpaceAccessController
    /// The app's one passkey controller: pages refresh it and settings show it.
    let passkeyAccess: BrowserPasskeyAccessController
    /// Whether agents can reach Crest now: the agent service keeps it and
    /// settings show it.
    let agentEndpoint = BrowserAgentEndpointStatus()
    /// The DevTools port, on until the person turns it off in Settings.
    private(set) lazy var devTools = BrowserMacDevTools(application: self)
    let shortcuts: BrowserShortcutStore
    private let catalogWords: BrowserCatalogWords
    let spaceSettingsPresentation: BrowserSpaceSettingsPresentationState
    let softwareUpdates: BrowserSoftwareUpdateService
    let sidebarWidgets: BrowserSidebarWidgets
    let pagePoolRegistry: BrowserPagePoolRegistry
    /// Asks the core whether the app may quit, and the person about downloads
    /// in progress.
    let quitPreparation: BrowserQuitPreparation
    /// Whether the private window may close when the person asks: closing it
    /// ends private browsing, so the core asks every page it hosts, its Quick
    /// Windows' too.
    let privateWindowCloseGate: BrowserWindowCloseGate
    /// Answers the core's questions about every engine's downloads: where each
    /// file goes, and whether to keep one its engine warned about.
    let downloadPrompts: BrowserDownloadPrompts
    /// Confirms each download that finishes while the app is running.
    let downloadNotices: BrowserDownloadNotices
    /// Offers another engine for protected video the page cannot play.
    let engineMoveNotices: BrowserEngineMoveNotices
    /// Follows the system's memory pressure for every window's pages; nil in
    /// an isolated launch, which leaves its pages alone.
    let memoryPressure: BrowserMemoryPressureMonitor?
    let startupBehavior: StartupBehavior
    /// The window that opens on `startupBehavior`: the frontmost of the
    /// windows the launch opened, or none when setup handed the launch the
    /// tabs to show. Every other window opens on the tab it left.
    var startupWindowID: UUID? = BrowserMacWindowRequest.initial.id
    /// The windows the launch opens on the Start Page instead, while it opens
    /// them, when the person chose not to reopen pages after a launch that
    /// ended while it reopened them.
    var startPageWindowIDs: Set<UUID> = []
    let presentsInstalledApplicationUI: Bool
    /// Whether a tool started Crest in the background, so the launch's
    /// windows open without taking focus.
    let launchesInBackground: Bool
    /// The launch flags as the core reads them.
    let launchEnvironment: LaunchEnvironment
    /// The view an engine anchors its popups to behind Site Controls.
    let siteControlAnchor: BrowserSiteControlAnchor?

    /// The browser windows, frontmost first, by the identity each has in the
    /// core: the order AppKit stacks them in, then any it leaves out, such as
    /// a minimized one. The core's window decisions read them in this order.
    var stackedWindowIDs: [UUID] {
        let pools = [privatePages] + windowCoordinator.openWindowPages
        let windows = pools.compactMap { pool in pool.presentationWindow.map { (window: $0, id: pool.windowID) } }
        let stacked = NSApp.orderedWindows.compactMap { window in windows.first { $0.window === window }?.id }
        return stacked + windows.map(\.id).filter { !stacked.contains($0) }
    }

    /// The library this launch opens, which it opens before anything else.
    /// `reviewPersistenceID` names the isolated store a review build of this
    /// composition keeps, so each engine's review app has its own. A test run
    /// the review build hosts keeps nothing, as in every other host.
    static func library(reviewPersistenceID: String = "core-native-ui-review") -> BrowserLaunchLibrary {
        #if CREST_REVIEW_BUILD
            // Tests and paired desktop comparisons each supply their own
            // isolated session. Ordinary review launches reopen the named one.
            let reviewLaunch = BrowserLaunchEnvironment.current
            if !reviewLaunch.isXCTestRuntime && !reviewLaunch.presentsDesktopComparison {
                BrowserLaunchEnvironment.applyReviewBuildDefaults(persistenceID: reviewPersistenceID)
            }
        #endif
        return BrowserLaunchLibrary(launchEnvironment: BrowserLaunchEnvironment.current)
    }

    /// - Parameters:
    ///   - opened: The core over the library this launch opened.
    ///   - defaultEngine: The engine new pages open on; nil makes it WebKit,
    ///     which every composition registers.
    ///   - siteControlAnchor: A view an engine anchors its popups to behind
    ///     each window's Site Controls button.
    init(
        opened: CrestCore.Opened, defaultEngine: (any NativeEngineBinding)? = nil,
        siteControlAnchor: BrowserSiteControlAnchor? = nil
    ) throws {
        self.siteControlAnchor = siteControlAnchor
        _ = BrowserPictureInPicturePresenter.installed
        let launchEnvironment = BrowserLaunchEnvironment.current
        let usesIsolatedLaunch = launchEnvironment.requiresIsolation
        let usesEphemeralProfileStorage =
            launchEnvironment.usesEphemeralProfileStorage
        BrowserMacWebTextAssistancePreference.configure()
        presentsInstalledApplicationUI =
            launchEnvironment.presentsInstalledApplicationUI
        launchesInBackground = launchEnvironment.launchesInBackground
        // Import review and manual setup belong to the currently open wizard.
        // Retire drafts written by earlier releases before any new window opens.
        if !usesIsolatedLaunch {
            BrowserOnboardingLegacyDraftCleanup.clear()
        }
        // One core per process. It keeps the session file, every window of
        // both browsing modes shares it, and standard and private windows each
        // share one download center over it.
        let core = try CrestCore(opened)
        let webKit = WebKitEngineBinding(keepsProfilesInMemory: usesEphemeralProfileStorage)
        core.engines.register(webKit, isDefault: defaultEngine == nil)
        if let defaultEngine { core.engines.register(defaultEngine, isDefault: true) }
        // The core's device store keeps what an older release kept in its
        // defaults, carried once; the link preferences come first, since every
        // window's store reads them.
        BrowserDeviceAppearanceStore.shared.adopt(into: core, environment: launchEnvironment)
        // The window's chrome layout: the person's own, or the one their
        // settings describe until they customize it.
        _ = try? core.send(AdoptDeviceLayout())
        let legacyDevice = BrowserLegacyDeviceDefaults.read(for: launchEnvironment)
        BrowserLinkPreferenceStore.adopt(legacyDevice.linkPreferences, into: core)
        // The page and download preferences come next, since every page reads
        // them.
        _ = try? core.send(legacyDevice.preferences)
        BrowserDefaultPageZoomStore.configure(core: core)
        BrowserWebKitFeatureFlagStore.configureForLaunch(usesIsolatedLaunch: usesIsolatedLaunch, core: core)
        BrowserPlatformDownloadPreferences.configure(core: core)
        let browser = try BrowserStore.production(core: core, launchEnvironment: launchEnvironment)
        #if SLICCY
            SliccySessionCookies.keep(for: webKit, opening: browser, in: launchEnvironment)
        #endif
        // The search catalog carries the engines the Spaces chose before the
        // device kept one, so it restores once the stored session is open.
        BrowserSearchCatalog.restore(into: core)
        BrowserAppPreferenceStore.shared.bind(
            to: browser, legacy: LegacyAppPreferences.read(for: launchEnvironment))
        BrowserLegacyNowPlayingChoice.move(for: launchEnvironment, into: browser)
        BrowserAppPreferenceStore.shared.reconcileWebKitSpellChecking()
        TabTidying.shared.follow(BrowserAppPreferenceStore.shared)
        let privateBrowser = BrowserStore.privateBrowsing(core: core)
        let passkeyAccess = BrowserPasskeyAccessController(core: core)
        let cloudSync =
            usesIsolatedLaunch
            ? BrowserCloudSyncController.isolated(core: core)
            : BrowserCloudSyncController(core: core)
        core.syncJournalChangeHandler = { [weak cloudSync] in
            Task { await cloudSync?.localChangesDidStage() }
        }
        let privateTransientBrowsing = BrowserTransientBrowsingCoordinator()
        let spaceAccess = BrowserSpaceAccessController()
        spaceAccess.announce = { message in
            BrowserNoticeCenter.shared.post(BrowserNotice(message: message, systemImage: "lock.fill"))
        }
        browser.attachSpaceAccess(spaceAccess)
        privateBrowser.attachSpaceAccess(spaceAccess)
        let spaceSettingsPresentation =
            BrowserSpaceSettingsPresentationState()
        // The core keeps every Space's site permission choices and decides
        // which ones the device store keeps: never a private Space's.
        let permissionCenter = BrowserSitePermissionCenter(core: core)
        permissionCenter.adoptLegacyRecords(legacyDevice.sitePermissions)
        let hostedNotificationCenter = BrowserHostedWebNotificationSystemCenter()
        self.hostedNotificationCenter = hostedNotificationCenter
        let sidebarDefaults: UserDefaults?
        if usesIsolatedLaunch, let isolationID = launchEnvironment.persistentIsolationID {
            sidebarDefaults = UserDefaults(
                suiteName: BrowserLaunchEnvironment.isolatedDefaultsSuiteName(isolationID: isolationID))
        } else {
            sidebarDefaults = usesIsolatedLaunch ? nil : .standard
        }
        // An isolated launch keeps its engine session state behind the same
        // boundary as Crest's browser-session and sync owners.
        let tabStateArchive = BrowserTabStateArchive.forLaunch(launchEnvironment)
        // The engines publish to macOS Now Playing and handle its commands.
        // Crest observes their sessions for its own media controls.
        let mediaSessions = BrowserMediaSessionStore(core: core)
        let isolatedSoftwareUpdateFeed =
            launchEnvironment.isolatedSoftwareUpdateFeedURL
        let updatePreferences =
            usesIsolatedLaunch && (launchEnvironment.persistentIsolationID == nil || isolatedSoftwareUpdateFeed != nil)
            ? nil : launchEnvironment.deviceDefaults
        let softwareUpdates = BrowserSoftwareUpdateService(
            isEnabled: presentsInstalledApplicationUI
                && (!usesIsolatedLaunch || isolatedSoftwareUpdateFeed != nil),
            preferences: updatePreferences,
            defaultChannel: isolatedSoftwareUpdateFeed.map { _ in .development },
            feedURLOverride: isolatedSoftwareUpdateFeed
        )
        if usesIsolatedLaunch,
            let fixture = launchEnvironment.softwareUpdateWidgetFixture
        {
            softwareUpdates.presentIsolatedSidebarWidgetFixture(fixture)
        }
        let sidebarWidgets = BrowserSidebarWidgets(core: core, media: mediaSessions, updater: softwareUpdates.model)
        if launchEnvironment.presentsShowcaseSession, let profileID = browser.shownSpace?.profileID {
            core.addShowcaseDownloads(profileID: profileID)
        }
        let pages = BrowserPagePool(
            browser: browser,
            usesEphemeralWebsiteDataStores: usesEphemeralProfileStorage,
            permissionCenter: permissionCenter,
            hostedNotificationCenter: hostedNotificationCenter,
            mediaSessionStore: mediaSessions,
            passkeyAccess: passkeyAccess,
            loadHTTPAuthenticationCredential: { protectionSpace, spaceID in
                try await browser.passwords.httpAuthenticationCredential(
                    for: protectionSpace,
                    in: spaceID
                )
            },
            saveHTTPAuthenticationCredential: { request, spaceID in
                try await browser.passwords.saveHTTPAuthenticationCredential(
                    username: request.username,
                    password: request.password,
                    protectionSpace: request.protectionSpace,
                    in: spaceID,
                    replacing: request.replacing
                )
            },
            tabStateArchive: tabStateArchive,
            openModifiedLink: { url, spaceID, selecting in
                browser.openModifiedLink(url, in: spaceID, selecting: selecting)
            },
            splitLinkHost: browser.splitLinkHost,
            linkDestinationHost: BrowserLinkDestinationHost(browser: browser, spaceAccess: spaceAccess),
            activateHostedNotificationSource: { spaceID, tabID in
                browser.selectSpace(spaceID)
                browser.selectTab(tabID)
            }
        )
        let privatePages = BrowserPagePool(
            browser: privateBrowser,
            workspaceKind: .private,
            permissionCenter: permissionCenter,
            passkeyAccess: passkeyAccess,
            openModifiedLink: { url, spaceID, selecting in
                privateBrowser.openModifiedLink(url, in: spaceID, selecting: selecting)
            },
            transientBrowsing: privateTransientBrowsing,
            splitLinkHost: privateBrowser.splitLinkHost,
            linkDestinationHost: BrowserLinkDestinationHost(browser: privateBrowser, spaceAccess: spaceAccess)
        )
        browser.tabCopying = pages
        privateBrowser.tabCopying = privatePages
        let windowLayouts = BrowserWindowLayouts(defaults: sidebarDefaults)
        // The device store keeps whether setup was completed here, carried
        // once from what an older release kept in its defaults.
        _ = try? core.send(AdoptSetupCompletion(completed: legacyDevice.setupCompleted))
        BrowserReleasePage.noteLaunch(in: core, environment: launchEnvironment)
        let onboardingProgress = BrowserOnboardingProgressStore(
            core: core, environment: launchEnvironment.coreEnvironment,
            forcesSetup: launchEnvironment.forcesMacOnboardingSetup)
        let startupBehavior = browser.startupBehavior(for: launchEnvironment)
        // The core carries what each window showed into its own records once;
        // launch cleanup then keeps every tab a saved window will show.
        windowLayouts.adoptLegacyRecords(into: core)
        browser.sweepAtLaunch()
        self.browser = browser
        self.cloudSync = cloudSync
        filterLists = BrowserFilterListUpdater(core: core)
        self.onboardingProgress = onboardingProgress
        let initialLayout = windowLayouts.layout(for: BrowserMacWindowRequest.initial.id)
        self.chrome = BrowserChromeState(
            sidebarIsPresented: initialLayout?.sidebarIsPresented ?? true
        )
        let windowCoordinator = BrowserMacWindowCoordinator(
            browser: browser, pages: pages, spaceAccess: spaceAccess, windowLayouts: windowLayouts)
        self.windowCoordinator = windowCoordinator
        pictureInPictureActivity = BrowserMacPictureInPictureActivity(spaceAccess: spaceAccess) {
            [weak privatePages, weak windowCoordinator] window in
            if let privatePages, privatePages.presentationWindow === window { return privatePages }
            return windowCoordinator?.openWindowPages.first { $0.presentationWindow === window }
        }
        self.privateBrowser = privateBrowser
        self.privateChrome = BrowserChromeState()
        self.privateTransientBrowsing = privateTransientBrowsing
        self.spaceAccess = spaceAccess
        self.spaceSettingsPresentation = spaceSettingsPresentation
        let shortcuts = BrowserShortcutStore(core: core, legacyOverrides: legacyDevice.shortcuts)
        if let layout = BrowserShortcutKeyboardLayout.current { shortcuts.adoptShiftedDigits(layout.shiftedDigits) }
        shortcuts.report(CrestPlatformLayout.readsRightToLeft ? .rightToLeft : .leftToRight)
        self.shortcuts = shortcuts
        catalogWords = BrowserCatalogWords(core: core)
        self.passkeyAccess = passkeyAccess
        self.softwareUpdates = softwareUpdates
        self.sidebarWidgets = sidebarWidgets
        self.pages = pages
        self.privatePages = privatePages
        pagePoolRegistry = BrowserPagePoolRegistry(primary: pages)
        quitPreparation = BrowserQuitPreparation(core: core) {
            browser.family.activeSpaceDeletions.union(privateBrowser.family.activeSpaceDeletions)
        }
        privateWindowCloseGate = BrowserWindowCloseGate(core: core) { [windowID = privateBrowser.windowID] in
            PrepareToCloseWindows(requestID: UUID(), windowIDs: [windowID])
        }
        downloadNotices = BrowserDownloadNotices(core: core, access: spaceAccess)
        engineMoveNotices = BrowserEngineMoveNotices(core: core)
        let downloadDialogs = BrowserDialogPresenter()
        downloadPrompts = BrowserDownloadPrompts(core: core) { asked, dismissal in
            let spaceName = asked.spaceID.flatMap {
                browser.spaceModel($0)?.settings.name ?? privateBrowser.spaceModel($0)?.settings.name
            }
            return await downloadDialogs.approveDownload(asked, spaceName: spaceName, dismissal: dismissal)
        }
        self.startupBehavior = startupBehavior
        self.launchEnvironment = launchEnvironment.coreEnvironment
        memoryPressure =
            usesIsolatedLaunch
            ? nil : BrowserMemoryPressureMonitor(core: core) { [pagePoolRegistry] in pagePoolRegistry.livePools }
        BrowserPictureInPicturePresenter.configure(
            findSourcePage: { [weak self] view in
                guard let self else { return nil }
                return ([privatePages] + pagePoolRegistry.livePools).lazy.flatMap(\.livePages).first { page in
                    view.isDescendant(of: page.nativeView)
                }
            },
            openSettings: { [weak self] page, window in
                self?.openPictureInPictureSettings(from: page, in: window)
            })
        browser.family.configureSpaceDataCleanup(pagePoolRegistry, from: browser)
        memoryPressure?.start()
    }

    func settingsTabContent(
        browser: BrowserStore, pages: BrowserPagePool,
        presentation: BrowserSpaceSettingsPresentationState
    ) -> BrowserSettingsTabContent {
        BrowserSettingsTabContent { [self] runtime in
            BrowserSettingsView(
                browser: browser.profileSettingsBrowser, window: browser, pages: pages, cloudSync: cloudSync,
                spaceAccess: spaceAccess, dataDeleter: pagePoolRegistry, shortcuts: shortcuts,
                spaceSettingsPresentation: presentation,
                usesLiveSidebar: !browser.isTemporaryWorkspace,
                tabState: runtime.model(BrowserSettingsTabState.self) { BrowserSettingsTabState() },
                tabAssignment: runtime.assignment
            )
        }
    }

    /// Opens the release page of the update the card presents, on the channel
    /// it came from, as a new tab in the Space the window of `browser` shows.
    private func updateReleasePage(
        owner: AnyObject, browser: BrowserStore, pages: BrowserPagePool
    ) -> BrowserSoftwareUpdateReleasePageAction {
        BrowserSoftwareUpdateReleasePageAction(owner: owner) { [softwareUpdates] version in
            let page = BrowserReleasePage(version: version, channel: softwareUpdates.channel.releaseChannel)
            guard let space = browser.shownSpace, browser.openLink(page.url, in: space.id) != nil else { return }
            pages.select()
        }
    }

    /// What the browser window `model` shows.
    func browserWindowContent(_ model: BrowserMacWindowModel, showsItsTab: Bool = false) -> some View {
        BrowserMacWindowScene(
            model: model, coordinator: windowCoordinator,
            pagePoolRegistry: pagePoolRegistry, spaceAccess: spaceAccess,
            spaceSettingsPresentation: spaceSettingsPresentation,
            startupBehavior: startPageWindowIDs.contains(model.id)
                ? .showStartPage : model.id == startupWindowID && !showsItsTab ? startupBehavior : .lastActiveTab,
            shortcuts: shortcuts, softwareUpdates: softwareUpdates
        )
        .environment(
            \.browserSettingsTabContent,
            settingsTabContent(
                browser: model.browser, pages: model.pages, presentation: model.spaceSettingsPresentation)
        )
        .environment(softwareUpdates)
        .environment(passkeyAccess)
        .environment(agentEndpoint)
        .environment(devTools)
        .environment(browser.core)
        .environment(browser.core.engines)
        .environment(\.browserSidebarWidgets, sidebarWidgets)
        .environment(\.browserSiteControlAnchor, siteControlAnchor)
        .environment(\.filterListUpdater, filterLists)
        .environment(
            \.browserSoftwareUpdateReleasePage,
            updateReleasePage(owner: model, browser: model.browser, pages: model.pages)
        )
    }

    var privateWindowContent: some View {
        BrowserRootView(
            browser: privateBrowser,
            pages: privatePages,
            chrome: privateChrome,
            transientBrowsing: privateTransientBrowsing,
            spaceSettingsPresentation: spaceSettingsPresentation,
            startupBehavior: .lastActiveTab,
            shortcuts: shortcuts
        )
        .modifier(BrowserChromeAppearancePersistence())
        .environment(softwareUpdates)
        .environment(passkeyAccess)
        .environment(agentEndpoint)
        .environment(devTools)
        .environment(privateBrowser.core)
        .environment(privateBrowser.core.engines)
        .environment(
            \.browserSidebarWidgets,
            sidebarWidgets
        )
        .frame(
            minWidth: BrowserMacWindowKind.browserMinimumContentSize.width,
            minHeight: BrowserMacWindowKind.browserMinimumContentSize.height
        )
        .preferredColorScheme(.dark)
        .environment(
            \.browserSettingsTabContent,
            settingsTabContent(
                browser: privateBrowser, pages: privatePages, presentation: spaceSettingsPresentation)
        )
        .environment(\.browserSiteControlAnchor, siteControlAnchor)
        .environment(\.filterListUpdater, filterLists)
        .environment(
            \.browserSoftwareUpdateReleasePage,
            updateReleasePage(owner: privateBrowser, browser: privateBrowser, pages: privatePages)
        )
        .background(
            BrowserMacWindowAttachment(
                attach: { window in
                    self.privatePages.bindNativeWindow(window)
                    self.privatePages.setWindowFocused(window.isKeyWindow)
                },
                focusChanged: { self.privatePages.setWindowFocused($0) },
                close: {
                    self.privatePages.setWindowFocused(false)
                    self.privatePages.bindNativeWindow(nil)
                }
            )
        )
    }

    /// Keeps the browser windows open now, as AppKit stacks them, for the
    /// next launch to reopen. Sent once a quit is allowed, before any window
    /// closes as the app goes; the core saves them before it returns.
    func rememberWindowsForLaunch() {
        _ = try? browser.core.send(RememberWindowsForLaunch(windowIDs: stackedWindowIDs))
    }

    func closePrivateBrowsingWindow() {
        privatePages.closePrivateBrowsingSession(
            privateBrowser.spaceModels.map(BrowserSpaceRuntimeAssignment.init(space:)))
        privateBrowser.resetPrivateBrowsingSession()
        privateChrome.dismissCommandPalette()
        privateTransientBrowsing.dismissPeek()
    }

}
