import AppIntents
import SwiftUI
import UIKit

@main
struct CrestMobileApp: App {
    @UIApplicationDelegateAdaptor private var delegate: MobileApplicationDelegate
    @State private var launch: BrowserApplicationLaunch<BrowserMobileApplication>
    @Environment(\.scenePhase) private var scenePhase

    /// Hands the App Intents shortcuts run the app's pages once it launched.
    init() {
        #if SLICCY
            // First of all, while no file there can belong to this launch.
            SliccyWritableStreamLeftovers.removeAfterLaunch()
        #endif
        let automation = BrowserAutomation()
        AppDependencyManager.shared.add(dependency: automation)
        _launch = State(
            initialValue: BrowserApplicationLaunch(
                opening: BrowserMobileApplication.library().open,
                building: { opened in
                    let application = try BrowserMobileApplication(opened: opened)
                    if application.presentsInstalledApplicationUI { automation.run(application.automation) }
                    return application
                }))
    }

    var body: some Scene {
        WindowGroup(for: MobileWindowRequest.self) { $request in
            Group {
                if let application = launch.value, application.presentsInstalledApplicationUI {
                    application.windowContent(id: request.id)
                } else if launch.failure != nil {
                    BrowserSessionRecoveryView(launch: launch)
                } else if launch.isPreparing {
                    BrowserLibraryPreparationView()
                } else {
                    EmptyView()
                }
            }
            .mobileBrowserWindowMinimumSize()
        } defaultValue: {
            MobileWindowRequest()
        }
        .mobileBrowserWindowSizing()
        .commands {
            if let application = launch.value {
                MobileBrowserCommands(shortcuts: application.shortcuts, application: application.performer)
            }
        }
        .onChange(of: scenePhase == .background, initial: true) { _, isInBackground in
            reportBackground(isInBackground)
        }
        .onChange(of: launch.value != nil, initial: true) {
            guard let application = launch.value else { return }
            // The phase may have been reported before there was a core to hear it.
            reportBackground(scenePhase == .background)
            delegate.follow(application.shortcuts, runningIn: application.performer)
        }
        .onChange(of: scenePhase) { _, phase in
            launch.value?.cloudSyncLifecycle.appPhaseDidChange(to: phase)
            #if SLICCY
                // Sliccy Browser shares its tabs with Sliccy on the Mac.
                SliccyTabSharing.shared.appPhaseDidChange(to: phase)
            #endif
            #if DEBUG
                // A debug build stays awake in front, so Web Inspector keeps
                // its pages while someone reads them from a Mac.
                if phase == .active { UIApplication.shared.isIdleTimerDisabled = true }
            #endif
        }
    }

    /// The app's phase is its most active window's, so it is in the background
    /// only once all its windows are. iOS ends the pages' processes there,
    /// which the core takes for no crash.
    private func reportBackground(_ isInBackground: Bool) {
        _ = try? launch.value?.browser.core.send(ReportAppBackground(inBackground: isInBackground))
    }
}

@MainActor
private final class BrowserMobileApplication {
    let browser: BrowserStore
    let cloudSync: BrowserCloudSyncController
    /// Syncs when a window goes to the background and when the app comes
    /// back.
    let cloudSyncLifecycle: MobileCloudSyncLifecycle
    /// Keeps the filter lists content blocking uses up to date.
    let filterLists: BrowserFilterListUpdater
    let onboardingProgress: BrowserOnboardingProgressStore
    let onboardingCoordinator: BrowserOnboardingCoordinator
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    /// The app's one passkey controller, which settings show.
    let passkeyAccess: BrowserPasskeyAccessController
    let shortcuts: BrowserShortcutStore
    /// Does what the core asks of the app while no window has the keyboard.
    let performer: MobileApplicationActionPerformer
    private let catalogWords: BrowserCatalogWords
    let sidebarWidgets: BrowserSidebarWidgets
    let permissionCenter: BrowserSitePermissionCenter
    let pageStoreRegistry: MobileBrowserPageStoreRegistry
    let mediaSessions: BrowserMediaSessionStore
    /// Every window shares one download center per browsing mode, over the
    /// process's one core.
    let downloads: MobileBrowserDownloads
    let privateDownloads: MobileBrowserDownloads
    /// Confirms each download that finishes while the app runs.
    let downloadNotices: BrowserDownloadNotices
    let tabStateArchive: (any BrowserTabStateArchiving)?
    /// The pictures of open tabs that tab cards draw after a relaunch, which
    /// every standard window shares.
    let tabPictureArchive: MobileTabPictureArchive?
    let windowLayouts: BrowserWindowLayouts
    let startupBehavior: StartupBehavior
    let automaticallyPresentsOnboarding: Bool
    let usesEphemeralWebsiteDataStores: Bool
    let presentsInstalledApplicationUI: Bool
    /// The app's one memory pressure monitor, which relieves every window's
    /// pages. The kernel's pressure events reach the app in the background and
    /// ahead of UIKit's warning, so they get ahead of a termination. Only an
    /// installed launch watches them; an isolated launch keeps its residency
    /// exactly where a test put it, and hears only UIKit's memory warning.
    let memoryPressure: BrowserMemoryPressureMonitor
    /// The DevTools port, on until the person turns it off in Settings.
    let devTools: MobileBrowserDevTools
    /// The pages shortcuts reach.
    let automation: MobileBrowserAutomation

    /// The library this launch opens, which it opens before anything else.
    static func library() -> BrowserLaunchLibrary {
        #if CREST_REVIEW_BUILD
            BrowserLaunchEnvironment.applyReviewBuildDefaults(persistenceID: "core-native-ui-review")
        #endif
        // An iPad and an Apple Vision Pro show several windows, an iPhone one.
        return BrowserLaunchLibrary(
            launchEnvironment: BrowserLaunchEnvironment.current,
            opensSeveralWindows: UIDevice.current.userInterfaceIdiom != .phone)
    }

    init(opened: CrestCore.Opened) throws {
        let launchEnvironment = BrowserLaunchEnvironment.current
        let forceOnboarding = launchEnvironment.forcesOnboardingWelcome
        let usesIsolatedLaunch = launchEnvironment.requiresIsolation
        BrowserAutomaticQuoteSubstitutionPreference.registerDefault()
        presentsInstalledApplicationUI =
            launchEnvironment.presentsInstalledApplicationUI
        // One core per process, keeping the session file and shared by every
        // window of both browsing modes.
        let core = try CrestCore(opened)
        // An isolated launch keeps every profile's website data in memory.
        let webKit = WebKitEngineBinding(keepsProfilesInMemory: usesIsolatedLaunch)
        core.engines.register(webKit, isDefault: true)
        // The core's device store keeps what an older release kept in its
        // defaults, carried once; the link preferences come first, since every
        // window's store reads them.
        BrowserDeviceAppearanceStore.shared.adopt(into: core, environment: launchEnvironment)
        // The bar and the wide window's layout: the ones the person arranged,
        // or Crest's own.
        _ = try? core.send(AdoptBarLayout())
        _ = try? core.send(AdoptTouchLayout(hasSystemColumn: MobileFoldingDevice.shared.hasSystemColumn))
        let legacyDevice = BrowserLegacyDeviceDefaults.read(for: launchEnvironment)
        BrowserLinkPreferenceStore.adopt(legacyDevice.linkPreferences, into: core)
        // The page preferences come next, since every page reads them.
        _ = try? core.send(legacyDevice.preferences)
        BrowserDefaultPageZoomStore.configure(core: core)
        let browser = try BrowserStore.production(core: core, launchEnvironment: launchEnvironment)
        #if SLICCY_INTUNE
            SliccyIntune.shared.open(in: browser)
        #endif
        #if SLICCY
            SliccySessionCookies.keep(for: webKit, opening: browser, in: launchEnvironment)
        #endif
        // The search catalog carries the engines the Spaces chose before the
        // device kept one, so it restores once the stored session is open.
        BrowserSearchCatalog.restore(into: core)
        BrowserAppPreferenceStore.shared.bind(
            to: browser, legacy: LegacyAppPreferences.read(for: launchEnvironment))
        BrowserLegacyNowPlayingChoice.move(for: launchEnvironment, into: browser)
        TabTidying.shared.follow(BrowserAppPreferenceStore.shared)
        let transientBrowsing = BrowserTransientBrowsingCoordinator()
        let cloudSync =
            usesIsolatedLaunch
            ? BrowserCloudSyncController.isolated(core: core)
            : BrowserCloudSyncController(core: core)
        core.syncJournalChangeHandler = { [weak cloudSync] in
            Task { await cloudSync?.localChangesDidStage() }
        }
        let spaceAccess = BrowserSpaceAccessController()
        browser.attachSpaceAccess(spaceAccess)
        // The core keeps every Space's site permission choices and decides
        // which ones the device store keeps: never a private Space's.
        let permissionCenter = BrowserSitePermissionCenter(core: core)
        permissionCenter.adoptLegacyRecords(legacyDevice.sitePermissions)
        // An unfinished manual setup waits in the device store for onboarding
        // to go on with it.
        _ = try? core.send(AdoptSetupDraft(draft: legacyDevice.manualSetupDraft))
        // An isolated launch keeps its engine session state behind the same
        // boundary as Crest's browser-session and sync owners.
        let tabStateArchive = BrowserTabStateArchive.forLaunch(launchEnvironment)
        let tabPictureArchive = MobileTabPictureFiles.forLaunch(launchEnvironment).map { files in
            MobileTabPictureArchive(browser: browser, files: files) { MobileTabCardPictures.areShown }
        }
        core.engines.webKit?.siteDataCleared = { [weak tabPictureArchive] profileID, hosts in
            tabPictureArchive?.forgetPictures(ofProfile: profileID, on: hosts)
        }
        let mediaSessions = BrowserMediaSessionStore(core: core)
        let sidebarWidgets = BrowserSidebarWidgets(core: core, media: mediaSessions)
        if launchEnvironment.presentsShowcaseSession, let profileID = browser.shownSpace?.profileID {
            core.addShowcaseDownloads(profileID: profileID)
        }
        let downloads = MobileBrowserDownloads(core: core, permissionCenter: permissionCenter)
        BrowserPlatformDownloadPreferences.configure(core: core)
        downloadNotices = BrowserDownloadNotices(core: core, access: spaceAccess)
        let privateDownloads = MobileBrowserDownloads(
            core: core,
            workspaceKind: .private,
            permissionCenter: permissionCenter
        )
        let pages = MobileBrowserPageStore(
            window: browser, usesEphemeralWebsiteDataStores: usesIsolatedLaunch,
            permissionCenter: permissionCenter,
            mediaSessionStore: mediaSessions, downloads: downloads, tabStateArchive: tabStateArchive,
            tabPictureArchive: tabPictureArchive, spaceAccess: spaceAccess, transientBrowsing: transientBrowsing)

        self.browser = browser
        self.cloudSync = cloudSync
        let cloudSyncLifecycle = MobileCloudSyncLifecycle(cloudSync: cloudSync, core: core)
        self.cloudSyncLifecycle = cloudSyncLifecycle
        filterLists = BrowserFilterListUpdater(core: core)
        // The device store keeps whether setup was completed here, carried
        // once from what an older release kept in its defaults.
        _ = try? core.send(AdoptSetupCompletion(completed: legacyDevice.setupCompleted))
        BrowserReleasePage.noteLaunch(in: core, environment: launchEnvironment)
        onboardingProgress = BrowserOnboardingProgressStore(
            core: core, environment: launchEnvironment.coreEnvironment,
            forcesSetup: launchEnvironment.forcesMobileOnboardingSetup)
        let onboardingCoordinator = BrowserOnboardingCoordinator()
        self.onboardingCoordinator = onboardingCoordinator
        self.pages = pages
        self.spaceAccess = spaceAccess
        // A finished download's notice opens the file in Quick Look.
        downloadNotices.open = { [weak pages] download in pages?.openDownload(download.id, in: .quickLook) }
        passkeyAccess = BrowserPasskeyAccessController(core: core)
        self.sidebarWidgets = sidebarWidgets
        // A hardware keyboard on iPad reads the same rebindable command table
        // the Mac menu bar does, composed exactly the way the Mac composes it.
        shortcuts = BrowserShortcutStore(core: core, legacyOverrides: legacyDevice.shortcuts)
        catalogWords = BrowserCatalogWords(core: core)
        performer = MobileApplicationActionPerformer(browser: browser, pages: pages)
        performer.followApplication()
        self.permissionCenter = permissionCenter
        let pageStoreRegistry = MobileBrowserPageStoreRegistry(primary: pages, tabPictureArchive: tabPictureArchive)
        self.pageStoreRegistry = pageStoreRegistry
        self.mediaSessions = mediaSessions
        self.downloads = downloads
        self.privateDownloads = privateDownloads
        self.tabStateArchive = tabStateArchive
        self.tabPictureArchive = tabPictureArchive
        if usesIsolatedLaunch {
            windowLayouts = BrowserWindowLayouts(
                defaults: launchEnvironment.persistentIsolationID.flatMap {
                    UserDefaults(suiteName: BrowserLaunchEnvironment.isolatedDefaultsSuiteName(isolationID: $0))
                })
        } else {
            windowLayouts = BrowserWindowLayouts(defaults: .standard)
        }
        // The core carries what each scene showed into its own records once;
        // scenes restore from them later, and launch cleanup keeps every tab
        // one of them will show.
        windowLayouts.adoptLegacyRecords(into: core)
        browser.sweepAtLaunch()
        // Pictures an earlier run left of tabs that are gone go now.
        tabPictureArchive?.follow()
        automaticallyPresentsOnboarding =
            MobileBrowserWindowScene
            .presentsOnboardingAutomatically(
                forceOnboarding: forceOnboarding,
                usesIsolatedLaunch: usesIsolatedLaunch
            )
        startupBehavior = browser.startupBehavior(for: launchEnvironment)
        devTools = MobileBrowserDevTools(stores: pageStoreRegistry, spaceAccess: spaceAccess)
        automation = MobileBrowserAutomation(core: core, stores: pageStoreRegistry, spaceAccess: spaceAccess)
        let memoryPressure = BrowserMemoryPressureMonitor(core: core) { [pageStoreRegistry] in
            pageStoreRegistry.liveStores
        }
        if !usesIsolatedLaunch { memoryPressure.start() }
        self.memoryPressure = memoryPressure
        usesEphemeralWebsiteDataStores = usesIsolatedLaunch
        // The port opens at launch unless the person turned it off.
        if presentsInstalledApplicationUI { devTools.openAtLaunch() }
    }

    func windowContent(id windowID: UUID) -> some View {
        MobileBrowserWindowScene(
            id: windowID,
            rootBrowser: browser,
            permissionCenter: permissionCenter,
            pageStoreRegistry: pageStoreRegistry,
            spaceAccess: spaceAccess,
            cloudSyncLifecycle: cloudSyncLifecycle,
            tabStateArchive: tabStateArchive,
            tabPictureArchive: tabPictureArchive,
            windowLayouts: windowLayouts,
            startupBehavior: startupBehavior,
            memoryPressure: memoryPressure,
            usesEphemeralWebsiteDataStores: usesEphemeralWebsiteDataStores,
            onboardingProgress: onboardingProgress,
            onboardingCoordinator: onboardingCoordinator,
            automaticallyPresentsOnboarding: automaticallyPresentsOnboarding,
            mediaSessions: mediaSessions,
            downloads: downloads,
            privateDownloads: privateDownloads,
            automation: automation
        )
        .environment(cloudSync)
        .environment(onboardingCoordinator)
        .environment(passkeyAccess)
        .environment(devTools)
        .environment(
            \.browserSidebarWidgets,
            sidebarWidgets
        )
        .environment(\.filterListUpdater, filterLists)
        .modifier(MobileCommandKeys(shortcuts: shortcuts))
        .task {
            self.browser.family.configureSpaceDataCleanup(self.pageStoreRegistry, from: self.browser)
            #if SLICCY_INTUNE
                SliccyIntune.shared.attach(dataDeleter: self.pageStoreRegistry)
            #endif
            self.filterLists.start()
            #if SLICCY
                SliccyTabSharing.shared.start(browser: self.browser, cloudSync: self.cloudSync)
            #endif
            await self.cloudSync.start()
        }
    }
}
