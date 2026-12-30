import Foundation
import WebKit

/// WebKit's binding, on the Mac and on iPhone and iPad. It builds each page
/// the core asks WebKit to create: the page's configuration for its profile,
/// with the platform's own settings, in the profile's website data store and
/// with its Space's content rules, and the platform's web view, which the
/// page's owner then hosts. It keeps each profile's store itself: a private
/// page's profile, and every profile of a launch that keeps nothing on disk,
/// lives in a store of its own in memory, which goes when the core erases the
/// profile, as private browsing ending does; any other profile opens its
/// store on disk. It runs each load the core asks for in the page, once the
/// page's host is ready for it. A page the core closes keeping its state hands
/// the core WebKit's history and the address it shows, which the tab's next
/// page brings back in place of its first load; a popup and a private page
/// keep nothing. The owner tears the web view down when it releases the page.
/// Each page tells the binding when its media starts or stops, so the page
/// reports the media it runs to the core as that changes. The questions a
/// page's document asks go to the core, which the page's host shows the
/// person, and come back as the core settles them. The files its pages
/// download run as WebKit's own downloads, which it reports to the core. It
/// erases what WebKit keeps for a profile when the core asks, whether or not
/// any page of it opened this run.
@MainActor
final class WebKitEngineBinding: EngineBinding {
    // MARK: - Types

    struct WeakPage {
        weak var value: WebKitEnginePage?
    }

    struct WeakStore {
        weak var value: WKWebsiteDataStore?
    }

    /// A popup WebKit made for one of this binding's pages, which the page
    /// offered the core while WebKit waits: the configuration WebKit derived
    /// from the opener's, and the Space the opener browses in.
    struct Offer {
        let popup: WebKitPopup
        let space: SpaceModel?
        /// The page that asked for the window.
        let sourcePageID: UUID
        /// What the window was asked to load, which the page that asked for it
        /// loads instead when the core keeps the window in that page.
        let request: URLRequest
    }

    /// A modified link's request one of this binding's pages staged for the
    /// Peek the core opens for it, which replays the initiator's referrer.
    struct StagedLink {
        let request: URLRequest
        /// The page the link was followed in.
        let sourcePageID: UUID
        /// The store the source page browses in, which the Peek's page must
        /// share.
        weak var dataStore: WKWebsiteDataStore?
        let stagedAt: Date
    }

    // MARK: - Static Variables

    /// The system WebKit's version, which the build runs pages in, as the
    /// About credits and the build header show it.
    nonisolated static let version =
        (Bundle(for: WKWebView.self).infoDictionary?["CFBundleShortVersionString"] as? String)
        .map { "WebKit \($0)" }

    /// How long a staged link waits for its Peek, and how many may wait.
    private static let stagedLinkLifetime: TimeInterval = 300
    private static let stagedLinkLimit = 16

    // MARK: - Variables

    let integration = BrowserEngineRegistration.webKit
    private(set) weak var engines: Engines?
    /// Removes a profile's stores, which WebKit keeps on disk across runs.
    let profileStores: any BrowserEngineProfileRemoving
    /// Whether every profile keeps its website data in memory only, as an
    /// isolated launch's do.
    private let keepsProfilesInMemory: Bool
    /// The store each profile that keeps nothing on disk browses in, until the
    /// core erases the profile: every private profile's, and every profile's
    /// when the launch keeps nothing on disk.
    var memoryStores: [UUID: WKWebsiteDataStore] = [:]
    /// The store on disk each other profile's pages use, while one holds it,
    /// which its next page shares and a site's data is cleared from.
    private(set) var liveStores: [UUID: WeakStore] = [:]
    /// The content rules every page this binding builds applies, compiled once.
    let contentRules: WebKitContentRules
    /// The files this binding's pages download, which the core records.
    private(set) lazy var downloads = WebKitDownloads(binding: self, clock: clock)
    /// The pages' direct path to the views this binding built.
    private(set) lazy var enginePages = WebKitEnginePages(binding: self)
    /// The pages this binding built, while their owners keep them.
    var pages: [UUID: WeakPage] = [:]
    /// The questions this binding's pages raised, by prompt, until the core
    /// settles them.
    var prompts: [UUID: any WebKitPendingPrompt] = [:]
    /// How to close what each page's host shows for a question, until the
    /// question no longer waits.
    private var dismissals: [UUID: BrowserPromptDismissal] = [:]
    /// The links this binding's pages staged, by the identity the core
    /// stages them under, until a page loads one or the core drops it.
    var stagedLinks: [UUID: StagedLink] = [:]
    /// The popups this binding's pages offered the core, by offer, while the
    /// core decides on them.
    var offers: [UUID: Offer] = [:]
    /// The page this binding built for each offer the core adopted, until the
    /// page that offered it hands it to WebKit.
    var adoptedOffers: [UUID: WebKitEnginePage] = [:]
    /// The page built ahead for the next page the core opens in its profile,
    /// until one takes it or the binding lets it go.
    private var readyPage: WebKitReadyPage?
    /// Hears that the core had this binding clear what sites kept in a
    /// profile: those of the hosts named, or any of them where none are. An
    /// iPhone or iPad forgets the pictures of those tabs' pages then; the Mac
    /// keeps none and sets nothing here.
    var siteDataCleared: (@MainActor (_ profileID: UUID, _ hosts: [String]?) -> Void)?
    /// Brings back the session cookies of profiles on disk, in an app that
    /// keeps them.
    var sessionCookies: (any WebKitSessionCookieKeeping)?
    /// What the binding's downloads time their waits by.
    private let clock: any Clock<Duration>

    // MARK: - Initializers

    /// A binding whose profiles' stores `profileStores` removes, which keeps
    /// every profile in memory when `keepsProfilesInMemory`, and whose pages'
    /// content rules `contentRuleLists` compiles; nil compiles the core's
    /// rules as the launch allows. `clock` times what its downloads wait for.
    init(
        profileStores: any BrowserEngineProfileRemoving = WebKitBrowserWebsiteDataStoreRemover(),
        keepsProfilesInMemory: Bool = BrowserLaunchEnvironment.current.usesEphemeralProfileStorage,
        contentRuleLists: (any BrowserContentRuleListProviding)? = nil,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.clock = clock
        self.profileStores = profileStores
        self.keepsProfilesInMemory = keepsProfilesInMemory
        contentRules = WebKitContentRules(provider: contentRuleLists)
    }

    // MARK: - Actions - Binding

    func attach(to engines: Engines) {
        self.engines = engines
        if contentRules.provider == nil {
            contentRules.provider = BrowserContentRuleListProvider.forLaunch(core: engines.core)
        }
        engines.core.followPrompts(self)
    }

    func run(_ command: EngineCommand) {
        guard engines != nil else { return }
        command.perform(on: self)
    }

    /// The core this binding reports to, while it is attached.
    var core: CrestCore? { engines?.core }

    /// The page this binding built as `pageID`, while its owner keeps it.
    func page(_ pageID: UUID) -> WebKitEnginePage? {
        pages[pageID]?.value
    }

    /// Reports what one of this binding's pages or downloads did.
    func report(_ event: some EngineEvent) {
        engines?.report(event, from: self)
    }

    /// What the core answers about one of this binding's pages while WebKit
    /// waits; nil while the binding is not registered.
    func ask<Question: EngineQuestion>(_ question: Question) -> Question.Answer? {
        engines?.ask(question, from: self)
    }

    // MARK: - Actions - Staged links

    /// Keeps the request of a modified link `page` followed under a new
    /// identity, so the Peek the core opens for it replays the initiator's
    /// referrer instead of a bare address. Only a plain GET is staged: WebKit
    /// has no public way to hand another view a form body, the initiating
    /// origin, user activation or sandbox flags.
    func stageLink(_ request: URLRequest, from page: WebKitEnginePage) -> BrowserEngineNavigation? {
        guard let url = request.url, url.webScheme != nil,
            (request.httpMethod ?? "GET").uppercased() == "GET",
            request.httpBody == nil, request.httpBodyStream == nil
        else { return nil }
        let now = Date()
        stagedLinks = stagedLinks.filter {
            $0.value.dataStore != nil && now.timeIntervalSince($0.value.stagedAt) < Self.stagedLinkLifetime
        }
        if stagedLinks.count >= Self.stagedLinkLimit,
            let oldest = stagedLinks.min(by: { $0.value.stagedAt < $1.value.stagedAt })?.key
        {
            stagedLinks[oldest] = nil
        }
        var replay = URLRequest(url: url, cachePolicy: request.cachePolicy)
        if let referrer = request.value(forHTTPHeaderField: "Referer") {
            replay.setValue(referrer, forHTTPHeaderField: "Referer")
        }
        let linkID = UUID()
        stagedLinks[linkID] = StagedLink(
            request: replay, sourcePageID: page.id, dataStore: page.webView.configuration.websiteDataStore,
            stagedAt: now)
        return BrowserEngineNavigation(
            implementation: integration.implementationId, linkID: linkID, sourcePageID: page.id)
    }

    /// Asks the core to make the link `navigation` names the first load of
    /// `page`, when it loads `url`. False, forgetting the link, when it no
    /// longer applies: it is gone, heads elsewhere, was followed in another
    /// store, or the page has loaded something; or when the core refuses it.
    func stage(_ navigation: BrowserEngineNavigation, into page: WebKitEnginePage, expecting url: URL) -> Bool {
        guard navigation.implementation == integration.implementationId else { return false }
        let linkID = navigation.linkID
        guard let link = stagedLinks[linkID], link.request.url == url,
            link.dataStore === page.webView.configuration.websiteDataStore, page.webView.url == nil, let core
        else {
            stagedLinks[linkID] = nil
            return false
        }
        do {
            try core.send(
                StageLink(
                    pageID: page.id, sourcePageID: link.sourcePageID, stagedLinkID: linkID, url: url.absoluteString))
            return true
        } catch {
            stagedLinks[linkID] = nil
            return false
        }
    }

    // MARK: - Actions - Offered pages

    /// Offers the core `popup`, the page WebKit made for `opener`'s document
    /// to load `request`, as `PageOffered` from its opener, and answers the web
    /// view WebKit loads it in: the page's the core adopted it as, or nil when
    /// the core refused it. A window with no address from a Quick Window or
    /// Peek, which gets no page, may still be about to download a file, so it
    /// waits for that out of sight (see `WebKitDownloadWindow`). The core
    /// decides where the page shows, and it runs on WebKit, its opener's
    /// engine; one the core keeps in the opener instead, as a Quick Window or
    /// Peek keeps what it opens, loads `request` there. A window asked for
    /// with no address heads to the empty document. A popup that wants a
    /// window of its own is offered as one, in
    /// its opener's Space, on the Mac, whose Quick Windows show it; iPhone and
    /// iPad show every popup as a tab. The core adopts or refuses it on this
    /// stack, while WebKit waits, and the changes it made are applied before
    /// this returns, so the page's owner hosts the page, and answers its
    /// navigations, before WebKit starts the first one.
    func offer(
        _ popup: WebKitPopup, from opener: WebKitEnginePage, for request: URLRequest, foreground: Bool
    ) -> WKWebView? {
        guard let engines else { return nil }
        let offerID = UUID()
        let source = engines.core.state.pages[opener.id]
        let space = source.flatMap { engines.core.state.workspaces[$0.workspaceID]?.spaces.model($0.spaceID) }
        // `window.open()` without a destination reaches WebKit as a request
        // with no URL, or an empty one.
        let url = request.url.map(\.absoluteString).flatMap { $0.isEmpty ? nil : $0 } ?? "about:blank"
        offers[offerID] = Offer(popup: popup, space: space, sourcePageID: opener.id, request: request)
        defer { offers[offerID] = nil }
        #if os(macOS)
            let window = popup.wantsWindow ? source?.spaceID : nil
        #else
            let window: UUID? = nil
        #endif
        report(
            PageOffered(
                offerID: offerID, profileID: opener.profileID, sourcePageID: opener.id, windowID: nil, spaceID: window,
                url: url, foreground: foreground, placesAsNewTab: false))
        guard let page = adoptedOffers.removeValue(forKey: offerID) else {
            if url == "about:blank", window == nil, let source, source.tabID == nil, let space, !space.isLocked {
                return downloads.openWindow(
                    popup, from: opener,
                    showsPage: { [weak self, weak opener] request in
                        guard let self, let opener else { return }
                        offerAddress(of: popup, from: opener, for: request)
                    })
            }
            DiagnosticLog.popups.notice(
                "The core gave the window page \(opener.id) asked for no page of its own "
                    + "(window: \(popup.wantsWindow))")
            return nil
        }
        engines.core.drain()
        return page.webView
    }

    /// Offers the core the address `popup`, a window it gave `opener` no page
    /// for, went on to, which the core has `opener` load itself, as it does for
    /// a window that opens on its address. One the person kept as a tab since
    /// keeps the page it shows.
    private func offerAddress(of popup: WebKitPopup, from opener: WebKitEnginePage, for request: URLRequest) {
        guard let source = engines?.core.state.pages[opener.id], source.tabID == nil, let url = request.url else {
            return
        }
        let offerID = UUID()
        offers[offerID] = Offer(popup: popup, space: nil, sourcePageID: opener.id, request: request)
        defer { offers[offerID] = nil }
        report(
            PageOffered(
                offerID: offerID, profileID: opener.profileID, sourcePageID: opener.id, windowID: nil, spaceID: nil,
                url: url.absoluteString, foreground: true, placesAsNewTab: false))
    }

    // MARK: - Actions - Pages

    /// Keeps `page` as the binding's own, which its questions and its direct
    /// path reach while its owner keeps it.
    func keep(_ page: WebKitEnginePage) -> WebKitEnginePage {
        page.binding = self
        pages = pages.filter { $0.value.value != nil }
        pages[page.id] = WeakPage(value: page)
        return page
    }

    /// The page for `creation` in `space`: a popup's with the configuration
    /// WebKit derived from its opener's, as `popup` gives it, and any other's
    /// the page built ahead for its profile, or one of the binding's own. A
    /// page the core asked to bring back restores what it kept once its host
    /// attaches.
    func build(_ creation: CreatePage, in space: SpaceModel?, popup: WebKitPopup?) -> WebKitEnginePage {
        let contentRuleLists =
            space == nil ? [] : contentRules.ruleLists(for: core?.state.contentBlockingPolicy ?? .off)
        // A popup shares its opener's configuration, whose controller already
        // runs the media bridge and posts through the opener's handler.
        let ready = popup == nil ? takeReadyPage(serving: creation, applying: contentRuleLists) : nil
        let configuration =
            popup?.configuration ?? ready?.configuration
            ?? ownConfiguration(
                forProfile: creation.profileID, isPrivate: creation.isPrivate, applying: contentRuleLists)
        let spaceID = space?.id
        return WebKitEnginePage(
            id: creation.pageID,
            profileID: creation.profileID,
            webView: ready?.webView ?? BrowserPlatformWebKit.makeWebView(configuration: configuration),
            contentRuleLists: contentRuleLists,
            blocksSite: { [weak self] url in
                if DevToolsAllowedPages.current.exemptsFromBlocking(url) { return false }
                guard let spaceID, let core = self?.core else { return true }
                let origin = url.flatMap(SiteOrigin.init(url:))
                return (try? core.query(ContentBlockingApplies(spaceID: spaceID, origin: origin))) ?? true
            },
            ownsUserContentController: popup == nil,
            isPrivate: creation.isPrivate,
            restoring: creation.restoreState)
    }

    /// A configuration of the binding's own for a page of `profileID`,
    /// private when `isPrivate`: assembled for the profile's store and
    /// `contentRuleLists` with the platform's own settings, telling the
    /// binding when its media starts or stops.
    private func ownConfiguration(
        forProfile profileID: UUID, isPrivate: Bool, applying contentRuleLists: [WKContentRuleList]
    ) -> WKWebViewConfiguration {
        let configuration = BrowserPageConfiguration.make(
            forProfile: profileID,
            websiteDataStore: store(forProfile: profileID, isPrivate: isPrivate),
            contentRuleLists: contentRuleLists,
            preferredContentMode: BrowserPlatformWebKit.preferredContentMode,
            decorate: BrowserPlatformWebKit.decorate)
        WebKitMediaActivityBridge.install(in: configuration.userContentController) { [weak self] message in
            self?.mediaActivityMayHaveChanged(in: message.webView)
        }
        return configuration
    }

    /// Media in the page whose web view is `webView` started or stopped, so
    /// its host asks WebKit what the page runs now.
    private func mediaActivityMayHaveChanged(in webView: WKWebView?) {
        guard let webView, let page = page(showing: webView) else { return }
        page.host?.mediaActivityMayHaveChanged()
    }

    /// The page the binding built whose web view is `webView`, which a
    /// content bridge names when a popup posts through its opener's handler.
    func page(showing webView: WKWebView) -> WebKitEnginePage? {
        pages.values.lazy.compactMap(\.value).first { $0.webView === webView }
    }

    /// The website data store a page of `profileID` browses in: the
    /// profile's store in memory when the page is private or the launch keeps
    /// nothing on disk, made the first time a page of the profile asks for
    /// it; otherwise the profile's store on disk, which its pages share while
    /// one holds it.
    private func store(forProfile profileID: UUID, isPrivate: Bool) -> WKWebsiteDataStore {
        if isPrivate || keepsProfilesInMemory {
            if let store = memoryStores[profileID] { return store }
            let store = WKWebsiteDataStore.nonPersistent()
            memoryStores[profileID] = store
            return store
        }
        liveStores = liveStores.filter { $0.value.value != nil }
        if let store = liveStores[profileID]?.value { return store }
        let store = BrowserWebsiteDataStore.persistent(forProfile: profileID)
        liveStores[profileID] = WeakStore(value: store)
        sessionCookies?.storeOpened(store, forProfile: profileID)
        return store
    }

    // MARK: - Actions - Ready page

    /// Builds a page ahead for the next page the core opens in `profileID`'s
    /// store, private when `isPrivate`, so that page loads without waiting
    /// for WebKit to launch its process, which starts as the page is built.
    /// Keeps a page already built for the profile; lets go of one built for
    /// another.
    func keepPageReady(forProfile profileID: UUID, isPrivate: Bool) {
        if readyPage?.serves(profile: profileID, isPrivate: isPrivate) == true { return }
        let contentRuleLists = contentRules.ruleLists(for: core?.state.contentBlockingPolicy ?? .off)
        let configuration = ownConfiguration(forProfile: profileID, isPrivate: isPrivate, applying: contentRuleLists)
        readyPage = WebKitReadyPage(
            profileID: profileID,
            isPrivate: isPrivate,
            contentRuleLists: contentRuleLists,
            configuration: configuration,
            webView: BrowserPlatformWebKit.makeWebView(configuration: configuration))
    }

    /// Lets go of the page built ahead, and its process: any page, or only
    /// one built for `profileID`.
    func dropReadyPage(forProfile profileID: UUID? = nil) {
        guard let readyPage, profileID == nil || readyPage.profileID == profileID else { return }
        self.readyPage = nil
    }

    /// The page built ahead, applying `contentRuleLists`, which the page
    /// `creation` asks for takes when it browses where the page was built to.
    private func takeReadyPage(
        serving creation: CreatePage, applying contentRuleLists: [WKContentRuleList]
    ) -> WebKitReadyPage? {
        guard let readyPage, readyPage.serves(creation) else { return nil }
        self.readyPage = nil
        return readyPage.applying(contentRuleLists)
    }

    // MARK: - Actions - Data

    /// The store the profile's pages use now, or for one that keeps nothing
    /// in memory only, its store on disk once looked up, when it has one.
    /// Never creates a store the profile does not have.
    func existingStore(for profileID: UUID, ephemeral: Bool) -> @MainActor () async -> WKWebsiteDataStore? {
        var live = memoryStores[profileID] ?? liveStores[profileID]?.value
        // Cookies kept for the profile belong to its data, so its store opens
        // and takes them back first.
        if live == nil, !ephemeral, !keepsProfilesInMemory,
            sessionCookies?.keepsCookies(forProfile: profileID) == true
        {
            live = store(forProfile: profileID, isPrivate: false)
        }
        let looksOnDisk = live == nil && !ephemeral && !keepsProfilesInMemory
        return { [live] in
            if let live { return live }
            return looksOnDisk ? await Self.storeOnDisk(for: profileID) : nil
        }
    }

    /// Runs `erase`, which clears `categories` from the profile's store, so
    /// that session cookies kept for it go with its site data.
    func erasing<Answer>(
        _ categories: [BrowsingDataCategory], of profileID: UUID, _ erase: @MainActor () async -> Answer
    ) async -> Answer {
        guard categories.contains(.siteData), let sessionCookies else { return await erase() }
        return await sessionCookies.clearing(profile: profileID, erase)
    }

    /// The profile's store on disk, when it has one.
    static func storeOnDisk(for profileID: UUID) async -> WKWebsiteDataStore? {
        let identifier = BrowserLaunchEnvironment.current.websiteDataStoreIdentifier(forProfileID: profileID)
        guard await WKWebsiteDataStore.allDataStoreIdentifiers.contains(identifier) else { return nil }
        return WKWebsiteDataStore(forIdentifier: identifier)
    }

    // MARK: - Actions - Prompts

    /// Raises with the core a script dialog the document of page `pageID`
    /// opened. The core settles it with the person's answer, or declines it
    /// when nobody can give one.
    func raise(_ question: ScriptDialogQuestion, for pageID: UUID, answer: @escaping @MainActor (Bool, String?) -> Void)
    {
        guard let engines else { return answer(false, nil) }
        let promptID = UUID()
        prompts[promptID] = WebKitPendingScriptDialog(pageID: pageID, answer: answer)
        engines.report(ScriptDialogOpened(promptID: promptID, pageID: pageID, question: question), from: self)
    }

    /// Raises with the core a server's request for a user name and password
    /// a load of page `pageID` met. The core settles it with the credential
    /// to answer with, or declines it.
    func raise(
        _ question: AuthenticationQuestion, for pageID: UUID,
        answer: @escaping @MainActor (AuthenticationCredential?) -> Void
    ) {
        guard let engines else { return answer(nil) }
        let promptID = UUID()
        prompts[promptID] = WebKitPendingAuthentication(pageID: pageID, answer: answer)
        engines.report(AuthenticationChallenged(promptID: promptID, pageID: pageID, question: question), from: self)
    }

    /// Raises with the core, as `promptID`, a site's request in page `pageID`
    /// for a capability. The core answers it from the Space's choices, or
    /// settles it with the person's answer.
    func raise(
        _ question: PermissionQuestion, for pageID: UUID, promptID: UUID = UUID(),
        answer: @escaping @MainActor (Bool) -> Void
    ) {
        guard let engines else { return answer(false) }
        prompts[promptID] = WebKitPendingPermission(pageID: pageID, answer: answer)
        engines.report(PermissionRequested(promptID: promptID, pageID: pageID, question: question), from: self)
    }

    /// Takes back a question a page no longer asks: WebKit hears it declined,
    /// and the core stops waiting for it and records nothing.
    func withdraw(_ promptID: UUID) {
        guard let prompt = prompts.removeValue(forKey: promptID) else { return }
        prompt.decline()
        engines?.report(PromptWithdrawn(promptID: promptID), from: self)
    }

    /// Shows one of this binding's prompts with `show` on the host of page
    /// `pageID`, or declines it when no host can show it.
    private func present(
        _ promptID: UUID, on pageID: UUID, _ show: (any BrowserPromptPresenting, BrowserPromptDismissal) -> Void
    ) {
        guard let prompt = prompts[promptID] else { return }
        guard let presenter = pages[pageID]?.value?.host else {
            _ = try? engines?.core.send(prompt.declining(promptID))
            return
        }
        show(presenter, dismissal(for: promptID))
    }

    /// A new dismissal for a question a page's host shows.
    private func dismissal(for promptID: UUID) -> BrowserPromptDismissal {
        let dismissal = BrowserPromptDismissal()
        dismissals[promptID] = dismissal
        return dismissal
    }

    /// Declines what page `pageID` still asks, which closes with it.
    func declinePrompts(of pageID: UUID) {
        for (promptID, prompt) in prompts where prompt.pageID == pageID {
            prompts[promptID] = nil
            prompt.decline()
        }
    }
}

/// Shows a question the core asks about one of this binding's pages on the
/// page's host, and closes it once the core settles it. One no host can show
/// is declined.
extension WebKitEngineBinding: CorePromptHost {
    func ask(_ asked: ScriptDialogAsked) {
        present(asked.promptID, on: asked.pageID) { $0.ask(asked, dismissal: $1) }
    }

    func ask(_ asked: AuthenticationAsked) {
        present(asked.promptID, on: asked.pageID) { $0.ask(asked, dismissal: $1) }
    }

    func ask(_ asked: PermissionAsked) {
        present(asked.promptID, on: asked.pageID) { $0.ask(asked, dismissal: $1) }
    }

    /// The Chromium engine reviews extension installs; WebKit has none.
    func ask(_ asked: ExtensionInstallAsked) {}

    /// The download prompts choose where a download goes.
    func ask(_ asked: DownloadDestinationAsked) {}

    /// The download prompts ask whether a download may go ahead.
    func ask(_ asked: DownloadApprovalAsked) {}

    /// The quit preparation asks about downloads in progress.
    func ask(_ asked: QuitWithDownloadsAsked) {}

    func dismiss(_ settled: PromptSettled) {
        dismissals.removeValue(forKey: settled.promptID)?.dismiss()
    }
}

extension Engines {
    /// WebKit's binding, when the composition registered it.
    var webKit: WebKitEngineBinding? { bindings[.webKit] as? WebKitEngineBinding }
}
