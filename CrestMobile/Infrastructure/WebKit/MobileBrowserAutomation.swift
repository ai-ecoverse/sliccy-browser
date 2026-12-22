import UIKit
import WebKit

/// The pages and windows automations, such as shortcuts, reach on iPhone and
/// iPad: a tab's page in any Space of the person's own session, which loads
/// for the asking when it isn't loaded, and the window scene the person
/// brought to the front last, which shows what they ask. iOS keeps a page's
/// scripts running only while a window holds its web view, so one no card
/// shows waits behind the browser while the work on it lasts. Work on one tab
/// runs one piece at a time.
@MainActor
final class MobileBrowserAutomation: BrowserAutomationWindows {
    // MARK: - Types

    /// A tab's page as an automation reads it: scripts run in the page's own
    /// world, where WebMCP lives.
    private struct Page: BrowserAutomationPage {
        let page: MobileBrowserPage

        var address: String? { page.live.url }

        func evaluate(_ body: String, timeout: Duration) async throws -> Data {
            try await evaluate(body, in: .page, timeout: timeout)
        }

        func read(_ body: String, timeout: Duration) async throws -> Data {
            try await evaluate(body, in: .defaultClient, timeout: timeout)
        }

        private func evaluate(_ body: String, in world: WKContentWorld, timeout: Duration) async throws -> Data {
            let webView = page.webView
            let script = "return JSON.stringify(await (async () => {\n\(body)\n})()) ?? \"null\";"
            let evaluation = Evaluation()
            return try await withCheckedThrowingContinuation { continuation in
                evaluation.start(continuation)
                Task { @MainActor in
                    do {
                        let value = try await webView.callAsyncJavaScript(
                            script, arguments: [:], in: nil, contentWorld: world)
                        evaluation.finish(.success(Data(((value as? String) ?? "null").utf8)))
                    } catch {
                        evaluation.finish(.failure(BrowserAutomationFailure(error.localizedDescription)))
                    }
                }
                Task { @MainActor in
                    try? await Task.sleep(for: timeout)
                    evaluation.finish(.failure(BrowserAutomationFailure.timedOut))
                }
            }
        }
    }

    /// One script's evaluation, which answers once: with what the script
    /// answered, or with the failure of the first thing to go wrong, its
    /// time running out among them.
    private final class Evaluation {
        private var continuation: CheckedContinuation<Data, any Error>?

        func start(_ continuation: CheckedContinuation<Data, any Error>) {
            self.continuation = continuation
        }

        func finish(_ result: Result<Data, any Error>) {
            continuation?.resume(with: result)
            continuation = nil
        }
    }

    // MARK: - Static Variables

    /// How long a shortcut waits for a window scene to come up at most.
    private static let windowTimeout = Duration.seconds(10)

    /// How long a page takes to show a document at most before Crest reads
    /// it anyway.
    private static let settleTimeout = Duration.seconds(15)

    // MARK: - Variables

    let core: CrestCore
    private let stores: MobileBrowserPageStoreRegistry
    private let spaceAccess: BrowserSpaceAccessController
    private let parkingLot = MobileWebViewParkingLot()
    /// The work running on each tab, which the next piece on that tab waits
    /// for.
    private var tabWork: [UUID: Task<Void, Never>] = [:]
    /// The window scene the person brought to the front last.
    private weak var frontWindow: MobileBrowserWindowSceneModel?
    /// The shortcuts waiting for a window scene to come up, as on a launch
    /// for a shortcut.
    private var waitingForWindow: [UUID: CheckedContinuation<Void, Never>] = [:]
    /// What runs once the next window scene comes up.
    private var nextWindowWork: [@MainActor () async -> Void] = []

    var shownSpaceID: UUID? { frontWindow?.automationShownSpaceID }
    var shownTabID: UUID? { frontWindow?.automationShownTabID }
    var showsPrivateBrowsing: Bool { frontWindow?.automationModes?.showsPrivate() == true }

    // MARK: - Initializers

    init(core: CrestCore, stores: MobileBrowserPageStoreRegistry, spaceAccess: BrowserSpaceAccessController) {
        self.core = core
        self.stores = stores
        self.spaceAccess = spaceAccess
    }

    // MARK: - Actions - Windows

    /// Shows what shortcuts ask in `window` from now on, as the person
    /// brought it to the front.
    func windowDidBecomeActive(_ window: MobileBrowserWindowSceneModel) {
        frontWindow = window
        let waiting = waitingForWindow
        waitingForWindow = [:]
        for continuation in waiting.values { continuation.resume() }
        let work = nextWindowWork
        nextWindowWork = []
        Task { @MainActor in
            for piece in work { await piece() }
        }
    }

    func onNextWindow(_ work: @escaping @MainActor () async -> Void) async {
        guard frontWindow == nil else { return await work() }
        nextWindowWork.append(work)
    }

    func awaitWindow() async {
        guard frontWindow == nil else { return }
        await withCheckedContinuation { continuation in
            let id = UUID()
            waitingForWindow[id] = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: Self.windowTimeout)
                self?.waitingForWindow.removeValue(forKey: id)?.resume()
            }
        }
    }

    /// Lets go of `window` as it closes.
    func windowDidClose(_ window: MobileBrowserWindowSceneModel) {
        if frontWindow === window { frontWindow = nil }
    }

    func openTab(_ url: URL, in spaceID: UUID, shows: Bool) throws -> UUID {
        guard let tabID = try window().automationOpenTab(url, in: spaceID, shows: shows) else {
            throw BrowserAutomationFailure.noPage
        }
        return tabID
    }

    func showTab(_ tabID: UUID, in spaceID: UUID) throws {
        guard try window().automationShowTab(tabID, in: spaceID) else { throw BrowserAutomationFailure.noPage }
    }

    func closeTab(_ tabID: UUID, in spaceID: UUID) async -> Bool {
        if let frontWindow { return await frontWindow.automationCloseTab(tabID, in: spaceID) }
        // With no window up, as when a shortcut runs in the background, the
        // first window's store, which every Space of the session shares,
        // closes it.
        guard let browser = stores.liveStores.first(where: { !$0.isPrivateBrowsing })?.browser else { return false }
        return browser.closeTab(tabID, in: spaceID)
    }

    func showSpace(_ spaceID: UUID) throws {
        guard try window().automationShowSpace(spaceID) else { throw BrowserAutomationFailure.spaceUnavailable }
    }

    func openPrivateWindow(at url: URL?) throws {
        guard try window().automationOpenPrivate(at: url) else { throw BrowserAutomationFailure.noWindow }
    }

    func openQuickWindow(_ url: URL, in spaceID: UUID) throws {
        guard try window().automationOpenQuickWindow(url, in: spaceID) else {
            throw BrowserAutomationFailure.spaceUnavailable
        }
    }

    func openPeek(_ url: URL, over tabID: UUID, in spaceID: UUID) throws {
        guard try window().automationOpenPeek(url, over: tabID, in: spaceID) else {
            throw BrowserAutomationFailure.noShownTab
        }
    }

    /// The window scene in front, or the failure that says none is open.
    private func window() throws -> MobileBrowserWindowSceneModel {
        guard let frontWindow else { throw BrowserAutomationFailure.noWindow }
        return frontWindow
    }

    // MARK: - Actions - Pages

    func withPage<Value: Sendable>(
        _ tabID: UUID, _ work: @escaping @MainActor (any BrowserAutomationPage) async throws -> Value
    ) async throws -> Value {
        let earlier = tabWork[tabID]
        let result = Task { @MainActor () async -> Result<Value, any Error> in
            await earlier?.value
            do {
                return .success(try await self.onPage(tabID, work))
            } catch {
                return .failure(error)
            }
        }
        tabWork[tabID] = Task { _ = await result.value }
        return try await result.value.get()
    }

    /// Runs `work` on the page of tab `tabID` once it settled, which loads
    /// when it isn't loaded and waits behind the browser while no card shows
    /// it.
    private func onPage<Value>(_ tabID: UUID, _ work: (any BrowserAutomationPage) async throws -> Value)
        async throws -> Value
    {
        let reached: AutomationTab?
        do {
            reached = try core.query(AutomationTabs()).tabs.first { $0.tabID == tabID }
        } catch {
            throw BrowserAutomationFailure.rejected(error)
        }
        let unavailable = BrowserAutomationFailure.rejected(
            .automationTabUnavailable(AutomationTabUnavailable(tabID: tabID)))
        guard let reached else { throw unavailable }
        // A window over the tab's Space owns its pages; otherwise the first
        // window's store, which every Space of the session shares, does.
        let ownStores = stores.liveStores.filter { !$0.isPrivateBrowsing }
        guard
            let store = ownStores.first(where: { $0.browser.shownSpace?.id == reached.spaceID }) ?? ownStores.first,
            let space = store.browser.spaceModels.first(where: { $0.id == reached.spaceID })
        else { throw unavailable }
        guard !spaceAccess.isLocked(space) else { throw unavailable }
        guard let page = store.prepareResidentPage(for: tabID, in: space) else {
            throw BrowserAutomationFailure.noPage
        }
        let webView = page.webView
        let parks = webView.window == nil
        if parks { parkingLot.park([webView]) }
        defer { if parks { parkingLot.unpark(webView) } }
        let deadline = ContinuousClock.now + Self.settleTimeout
        while page.committedNavigationCount == 0 || page.live.isLoading || page.live.pendingURL != nil,
            ContinuousClock.now < deadline
        {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard page.live.url.flatMap(URL.init(string:))?.webScheme != nil else {
            throw BrowserAutomationFailure.notWebPage
        }
        return try await work(Page(page: page))
    }
}
