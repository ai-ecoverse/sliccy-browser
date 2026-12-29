import AppKit
import Observation
import WebKit

/// The DevTools port on the Mac: Chromium tabs pass through to the engine's
/// own agent, and WebKit tabs answer as `WebKitDevToolsPage` does on iPhone. A
/// Chromium page reaches plain `ws` on loopback, but WebKit refuses it from an
/// `https` page, so a second port speaks TLS for WebKit's pages. Both are on
/// for a fresh install and open at launch until the person turns them off,
/// which Crest remembers across launches, as it does turning them back on.
/// Neither shows a private window, a locked Space, or a page of an allowed
/// origin.
@Observable
@MainActor
final class BrowserMacDevTools: DevToolsBrowsing {
    // MARK: - Static Variables

    private static let allowedOriginsKey = ProductContainer.setting("devTools.allowedOrigins")
    private static let defaultOrigins = ["https://www.sliccy.ai"]

    // MARK: - Variables

    /// Where the port answers, while it is on.
    private(set) var endpoint: DevToolsEndpoint?
    /// Why the port couldn't open.
    private(set) var failure: LocalizedStringResource?
    private(set) var allowedOrigins: [String] {
        didSet { UserDefaults.standard.set(allowedOrigins, forKey: Self.allowedOriginsKey) }
    }
    /// Whether allowed websites may fetch from any site through Crest, past
    /// the CORS rules of sites that don't expect them.
    private(set) var reachesAnySite = BrowserNetworkAccess.current.isOn

    @ObservationIgnored private unowned let application: BrowserMacApplication
    @ObservationIgnored private var servers: [DevToolsServer] = []
    /// The link to Sliccy, the launcher, in a build entitled to it, which
    /// serves this same browser to the programs Sliccy lets in.
    @ObservationIgnored private(set) lazy var launcherLink = DevToolsLauncherLink(browser: self) { [weak self] in
        // The port's clients may still hold the pages' sessions.
        guard let self, servers.isEmpty else { return }
        WebKitDevToolsDocument.releaseAll()
    }

    @ObservationIgnored private let pageUserAgent = WebKitPageUserAgent()

    var isOn: Bool { endpoint != nil }

    /// A client tells WebKit's emulation from Chromium by the product's name,
    /// as it does on iPhone and iPad. The dual-engine build serves both
    /// engines' pages under the one name.
    let product =
        BrowserEngineRegistration.current.kind == .webKit
        ? "\(ProductIdentity.name) (WebKit)" : ProductIdentity.name

    // MARK: - Initializers

    init(application: BrowserMacApplication) {
        self.application = application
        allowedOrigins = UserDefaults.standard.stringArray(forKey: Self.allowedOriginsKey) ?? Self.defaultOrigins
    }

    // MARK: - Actions - Lifecycle

    /// Opens the port as Crest launches, when the person left it on or never
    /// turned it off.
    func openAtLaunch() {
        launcherLink?.openAtLaunch()
        guard DevToolsLaunchChoice().opensAtLaunch else { return }
        Task { await start() }
    }

    /// Turns the port on or off, and remembers the choice for later launches.
    func setOn(_ isOn: Bool) {
        DevToolsLaunchChoice().remember(isOn)
        if isOn {
            Task { await start() }
        } else {
            stop()
        }
    }

    private func start() async {
        guard servers.isEmpty else { return }
        failure = nil
        let origins = Set(allowedOrigins)
        do {
            let plain = DevToolsServer(browser: self, allowedOrigins: origins, identity: nil)
            endpoint = try await plain.start()
            servers = [plain]
        } catch {
            DiagnosticLog.devTools.error("The port couldn’t open: \(error)")
            failure = "The port couldn’t open."
            return
        }
        do {
            let certificate = try DevToolsCertificate()
            let secure = DevToolsServer(browser: self, allowedOrigins: origins, identity: certificate.identity)
            let securePoint = try await secure.start()
            servers.append(secure)
            DevToolsPin.shared.pin(
                fingerprint: certificate.fingerprint, endpoint: securePoint, allowedOrigins: origins)
            offerEndpoint()
        } catch {
            DevToolsCertificate.remove()
            DiagnosticLog.devTools.error("The allowed websites’ port couldn’t open: \(error)")
            failure = "The port for allowed websites couldn’t open, so they can’t control your tabs."
        }
    }

    /// Tells open pages of an allowed origin where the port is. Later ones hear
    /// it as they load.
    private func offerEndpoint() {
        for webView in application.pagePoolRegistry.livePools.flatMap(\.livePages).compactMap(\.webKitView) {
            guard let script = DevToolsPin.shared.clientScript(for: webView.url) else { continue }
            webView.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    private func stop() {
        failure = nil
        for server in servers { server.stop() }
        servers = []
        endpoint = nil
        DevToolsPin.shared.clear()
        DevToolsCertificate.remove()
    }

    // MARK: - Actions - Reaching any site

    /// Lets allowed websites fetch from any site, or stops them, and
    /// remembers the choice for later launches.
    func setReachesAnySite(_ isOn: Bool) {
        BrowserNetworkAccess.remember(isOn)
        reachesAnySite = isOn
        refreshNetworkBridges()
    }

    /// Gives open pages the network bridge, or takes it away, after who may
    /// use it changed.
    private func refreshNetworkBridges() {
        for page in application.pagePoolRegistry.livePools.flatMap(\.livePages) { page.refreshNetworkBridge() }
    }

    // MARK: - Actions - Origins

    func allow(_ text: String) {
        guard let origin = URL(string: text.trimmingCharacters(in: .whitespaces))?.devToolsOrigin,
            !allowedOrigins.contains(origin)
        else { return }
        allowedOrigins.append(origin)
        refreshNetworkBridges()
        restart()
    }

    func disallow(_ origin: String) {
        allowedOrigins.removeAll { $0 == origin }
        refreshNetworkBridges()
        restart()
    }

    private func restart() {
        guard isOn else { return }
        stop()
        Task { await start() }
    }

    // MARK: - Actions - Browsing

    /// The dual-engine build's engines send one each, so it names none.
    func userAgent() async -> String {
        guard BrowserEngineRegistration.current.kind == .webKit else { return ProductIdentity.name }
        return await pageUserAgent.value()
    }

    private func isProtected(_ url: URL) -> Bool {
        url.devToolsOrigin.map(allowedOrigins.contains) ?? false
    }

    /// The tabs a client may reach: those of unlocked Spaces in the person's
    /// own workspaces, which leave out private windows.
    private func reachableTabs() -> [(tab: TabStateModel, space: SpaceModel)] {
        let core = application.browser.core
        return core.state.workspaces.values.filter(\.kind.keepsAppPreferences).flatMap { workspace in
            workspace.spaces.models.filter { !application.spaceAccess.isLocked($0) }.flatMap { space in
                space.tabs.models.filter { $0.nativeContent == nil }.map { (tab: $0, space: space) }
            }
        }
    }

    private func reachable(_ id: String) -> (tab: TabStateModel, space: SpaceModel)? {
        guard let tabID = UUID(uuidString: id) else { return nil }
        return reachableTabs().first { $0.tab.id == tabID }
    }

    func targets() -> [DevToolsTarget] {
        reachableTabs().compactMap { tab, _ in
            guard let address = tab.url, let url = URL(string: address), !isProtected(url) else { return nil }
            return DevToolsTarget(id: tab.id.uuidString, title: tab.title, url: address)
        }
    }

    func attach(
        _ id: String, events: @escaping @MainActor (DevToolsPageEvent) -> Void
    ) async -> (any DevToolsPageSession)? {
        guard let reached = reachable(id),
            let page = application.pages.agentPage(for: reached.tab, in: reached.space)
        else { return nil }
        guard let webView = page.webKitView else {
            let isProtected: @MainActor (URL) -> Bool = { [weak self] url in self?.isProtected(url) ?? true }
            return EngineDevToolsPage(page: page.enginePage, isProtected: isProtected, events: events)
        }
        // A tab no window has shown has no size, so its page lays out to
        // nothing and pictures nothing. It takes the size of the window over
        // its Space, as it does for Crest's own agents, and lays out again
        // before the client reads it.
        if webView.window == nil, webView.frame.isEmpty,
            page.enginePage.holdRendering(true, size: application.renderingSize(over: reached.space))
        {
            try? await Task.sleep(for: .milliseconds(150))
        }
        let document = WebKitDevToolsDocument.shared(
            for: webView, targetID: id, observesPage: true,
            host: WebKitDevToolsDocument.Host(
                navigate: { [weak page] url in page?.corePage.load(url) }, reload: { [weak page] in page?.reload() },
                stepHistory: { [weak page] offset in page?.corePage.stepHistory(by: offset) },
                isProtected: { [weak self] url in self?.isProtected(url) ?? true }))
        return WebKitDevToolsPage(document: document, events: events)
    }

    func openTarget(url: URL, inBackground: Bool) async -> String? {
        guard !isProtected(url), let space = application.browser.shownSpace, !application.spaceAccess.isLocked(space),
            let tabID = application.browser.openNewTab(url: url, in: space.id, selecting: !inBackground)
        else { return nil }
        return tabID.uuidString
    }

    func closeTarget(_ id: String) -> Bool {
        guard let reached = reachable(id) else { return false }
        return application.browser.closeTab(reached.tab.id, in: reached.space.id)
    }

    func activateTarget(_ id: String) -> Bool {
        guard let reached = reachable(id) else { return false }
        return application.browser.activateSessionTab(reached.tab.id, in: reached.space.id)
    }

    /// Takes the sessions' runtime out of every page once the port closes,
    /// unless the link to Sliccy still serves a client.
    func releaseSessions() {
        guard launcherLink?.servesClients != true else { return }
        WebKitDevToolsDocument.releaseAll()
    }
}
