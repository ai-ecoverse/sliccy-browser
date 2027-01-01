import Foundation
import Observation
import WebKit

/// The same WebKit port serves desktop and mobile. Supplemental same-document
/// history stays with its engine rather than leaking WKBackForwardListItem to UI.
@Observable @MainActor
final class BrowserWebKitPageEngine: BrowserPageEngine {
    // MARK: - Types

    private struct HistoryStep {
        let origin: BrowserPageNavigationHistory
        let destination: WKBackForwardListItem
    }

    private struct HistoryTraversal {
        let navigation: WKNavigation
        let step: HistoryStep
        var isProvisional = false
        var stopRequested = false
        var pinnedOriginOnStop = false
        var retryAfterStop: UUID?
    }

    /// The history a stopped step left on screen, which WebKit's own place in
    /// its list may not say.
    private struct StoppedHistory {
        let origin: BrowserPageNavigationHistory
        let destination: WKBackForwardListItem
        /// WebKit's current item when the step stopped. Between sites WebKit
        /// can still name the step before this one.
        let current: WKBackForwardListItem?

        /// Whether `item`, WebKit's current one, only says where a step was
        /// going when it stopped.
        func wasLeft(at item: WKBackForwardListItem?) -> Bool { item === destination || item === current }
    }

    // MARK: - Variables

    let registration = BrowserEngineRegistration.webKit
    let webView: WKWebView
    var history = BrowserPageNavigationHistory()
    var nativeView: BrowserEngineView { webView }
    var currentURL: URL? { webView.url }
    /// The page's history as the core keeps it, brought up to date with
    /// WebKit's own list first.
    var reportedHistory: (entries: [PageHistoryEntry], current: Int)? {
        synchronizeHistory()
        return (stoppedHistory?.origin ?? history).reported
    }
    /// WebKit reports its native video presentation only to the UI delegate,
    /// which covers PiP entered from its own controls and cross-origin frames.
    /// The page that owns the delegate forwards the callback here.
    @ObservationIgnored var hasVideoInPictureInPicture = false
    /// What media the page ran when WebKit last answered, which the page's
    /// snapshot reports.
    @ObservationIgnored private(set) var knownMediaActivity: PageMediaActivity = []
    @ObservationIgnored private var stagedRequest: URLRequest?
    /// Whether the web view runs `WebKitRestoredTraversalBridge`, which it
    /// takes on the first restore of saved history.
    @ObservationIgnored private var runsRestoredTraversalBridge = false
    /// Whether the current history restore should trigger a fresh reload once
    /// its restored entry commits, so unloaded tabs refresh cached content.
    @ObservationIgnored private var reloadsAfterRestore = false
    @ObservationIgnored private var historyTraversal: HistoryTraversal?
    @ObservationIgnored private var stoppedHistory: StoppedHistory?
    /// WebKit can report a stopped load's failure before its replacement starts.
    @ObservationIgnored private weak var supersededStoppedNavigation: WKNavigation?
    @ObservationIgnored private var closeCompletion: (@MainActor (Bool) -> Void)?
    @ObservationIgnored private var closeTimeout: Task<Void, Never>?
    /// WebKit reported that the page may close, and the page has yet to say so.
    @ObservationIgnored private var isConfirmingClose = false
    /// The page's leave for another site, which its document may question.
    @ObservationIgnored let departure = WebKitPageDeparture()
    /// WebKit's warning over the page, which keeps the page back.
    @ObservationIgnored private(set) var fraudWarning: WebKitFraudWarning!
    /// Whether the person has yet to answer the page's question before it is left.
    @ObservationIgnored private(set) var isAskingToLeave = false

    /// The binding's page this port serves, which stages links through the
    /// core.
    @ObservationIgnored weak var enginePage: WebKitEnginePage?

    // MARK: - Initializers

    init(webView: WKWebView) {
        self.webView = webView
        fraudWarning = WebKitFraudWarning(webView: webView) { [weak self] in self?.enginePage?.closeItself() }
    }

    // MARK: - Actions - Navigation

    /// The link the core staged as the page's first load, through the
    /// binding, which its first load of that address replays.
    func stageNavigation(_ navigation: BrowserEngineNavigation, expecting url: URL) -> Bool {
        enginePage?.stage(navigation, expecting: url) ?? false
    }

    /// Keeps `request` as the page's first load, while the page has loaded
    /// nothing and keeps no other; false otherwise.
    func stage(_ request: URLRequest) -> Bool {
        guard stagedRequest == nil, webView.url == nil else { return false }
        stagedRequest = request
        return true
    }

    /// WebKit's own history of the page, once a document committed; a web
    /// view that never loaded has nothing worth keeping.
    func savedHistory() -> Data? {
        guard webView.backForwardList.currentItem != nil else { return nil }
        return webView.interactionState as? Data
    }

    /// Restores history `savedHistory()` kept; false when WebKit dropped it,
    /// which leaves the web view with no current entry.
    func restoreHistory(_ state: Data) -> Bool {
        // Supplements describe the list being replaced.
        clearHistoryTraversal()
        history = BrowserPageNavigationHistory()
        // A page restored from saved history misses WebKit's navigate event
        // on moves back to its restored entries; the bridge replays them.
        if !runsRestoredTraversalBridge {
            runsRestoredTraversalBridge = true
            WebKitRestoredTraversalBridge.install(in: webView.configuration.userContentController)
        }
        webView.interactionState = state
        guard webView.backForwardList.currentItem != nil else { return false }
        // WebKit restores interactionState from cache and drops a reload asked
        // before the restored entry commits, so wait for commit to refresh it.
        reloadsAfterRestore = true
        return true
    }

    /// Skips the post-restore reload when the restored entry would repost form
    /// data.
    func noteRestoredRequest(_ request: URLRequest) {
        guard reloadsAfterRestore else { return }
        if request.httpMethod?.uppercased() == "POST" {
            reloadsAfterRestore = false
        }
    }

    /// Skips the post-restore reload when WebKit already fetched fresh content
    /// or the restored entry is not an HTTP response.
    func noteRestoredResponse(_ response: URLResponse) {
        guard reloadsAfterRestore else { return }
        guard let http = response as? HTTPURLResponse else {
            reloadsAfterRestore = false
            return
        }
        let cacheControl = (http.value(forHTTPHeaderField: "Cache-Control") ?? "").lowercased()
        let pragma = (http.value(forHTTPHeaderField: "Pragma") ?? "").lowercased()
        if cacheControl.contains("no-store")
            || cacheControl.contains("no-cache")
            || cacheControl.contains("max-age=0")
            || pragma.contains("no-cache")
        {
            reloadsAfterRestore = false
        }
    }

    /// Starts the fresh reload after a cached history restore commits, keeping
    /// the restored back/forward list intact.
    func reloadAfterRestoreIfNeeded() -> WKNavigation? {
        guard reloadsAfterRestore else { return nil }
        reloadsAfterRestore = false
        return webView.reload()
    }

    /// Drops any pending post-restore reload when a restored navigation fails
    /// or another navigation replaces it.
    func cancelPendingRestoreReload() {
        reloadsAfterRestore = false
    }

    @discardableResult
    func synchronizeHistory() -> URL? {
        let list = webView.backForwardList
        if let stoppedHistory,
            stoppedHistory.wasLeft(at: list.currentItem)
                || (historyTraversal?.pinnedOriginOnStop == true
                    && list.currentItem === stoppedHistory.origin.currentItem)
        {
            return stoppedHistory.origin.currentItem?.url
        }
        stoppedHistory = nil
        history.synchronize(with: list)
        return list.currentItem?.url
    }

    func load(_ request: URLRequest) {
        retireHistoryTraversal()
        reloadsAfterRestore = false
        enginePage?.host?.navigationRequested(to: request.url)
        if let staged = stagedRequest {
            stagedRequest = nil
            if staged.url == request.url {
                webView.load(staged)
                return
            }
        }
        // A local document needs an explicit read-access root before WebKit will
        // give the document its own file origin; an ordinary request would load
        // the page without its stylesheets, scripts or images. The folder holding
        // the file is that root, which is what a saved page's resources sit in.
        if let url = request.url, ExternalLocalDocument.accepts(url) {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
            return
        }
        webView.load(request)
    }
    /// Shows the history entry `entryID` names, as WebKit keeps it; false
    /// when the page no longer keeps it.
    func goToHistoryEntry(_ entryID: UUID) -> Bool {
        reloadsAfterRestore = false
        synchronizeHistory()
        let shown = stoppedHistory?.origin ?? history
        let provisionalStep = historyTraversal.flatMap { $0.isProvisional ? $0.step : nil }
        let origin = provisionalStep?.origin ?? shown
        guard let item = shown.item(entryID) else { return false }
        if let traversal = historyTraversal, traversal.pinnedOriginOnStop, stoppedHistory != nil,
            traversal.step.destination === item
        {
            // The first request for this exact item is still ending. Keep the
            // core's selection and let the cancellation callback replay it.
            historyTraversal?.retryAfterStop = entryID
            return true
        }
        let previousStop = historyTraversal.flatMap { $0.stopRequested ? $0.navigation : nil }
        historyTraversal?.retryAfterStop = nil
        guard let navigation = webView.go(to: item) else { return false }
        if let previousStop { supersededStoppedNavigation = previousStop }
        historyTraversal = HistoryTraversal(
            navigation: navigation, step: HistoryStep(origin: origin, destination: item))
        enginePage?.host?.navigationRequested(to: item.url)
        return true
    }

    func reload(bypassingCache: Bool) {
        retireHistoryTraversal()
        if bypassingCache { webView.reloadFromOrigin() } else { webView.reload() }
    }

    func stopLoading() {
        historyTraversal?.stopRequested = true
        historyTraversal?.retryAfterStop = nil
        let provisional = historyTraversal.flatMap { $0.isProvisional ? $0.step : nil }
        if let provisional {
            historyTraversal?.pinnedOriginOnStop = true
            pinStoppedHistory(provisional)
        }
        // Stop can deliver a cancellation or a commit on this stack. Publish
        // the resulting cursor before the next Back or Forward can reach the core.
        webView.stopLoading()
        if provisional != nil { enginePage?.host?.navigationReporter?.reportHistory() }
    }

    func navigationDidStart(_ navigation: WKNavigation?) {
        departure.navigationStarted()
        if historyTraversal?.navigation === navigation {
            historyTraversal?.isProvisional = true
            // WebKit's place is the new step's from here on.
            stoppedHistory = nil
        } else {
            retireHistoryTraversal()
        }
    }

    /// Brings the history up to date with the document `navigation`
    /// committed. Answers whether it replaces the history a stopped step
    /// left, which the core must hear before this turn ends.
    func documentDidCommit(_ navigation: WKNavigation?) -> Bool {
        departure.documentCommitted(at: webView.url)
        let isTraversal = historyTraversal.map { $0.navigation === navigation } ?? false
        let hadStoppedHistory = stoppedHistory != nil || historyTraversal?.pinnedOriginOnStop == true
        retireHistoryTraversal()
        if !isTraversal, reloadsStoppedOrigin { return false }
        stoppedHistory = nil
        history.documentDidCommit(in: webView.backForwardList)
        return hadStoppedHistory
    }

    /// Whether the document that committed is the one a stopped step left on
    /// screen, loaded again. After a step to another site stops, WebKit goes
    /// on naming the page it never showed, even once this one reloads.
    private var reloadsStoppedOrigin: Bool {
        guard let stoppedHistory, stoppedHistory.wasLeft(at: webView.backForwardList.currentItem) else { return false }
        return webView.url == stoppedHistory.origin.currentItem?.url && webView.url != stoppedHistory.destination.url
    }

    func clearHistoryTraversal() {
        departure.navigationFailed()
        retireHistoryTraversal()
        stoppedHistory = nil
    }

    private func retireHistoryTraversal() {
        if let historyTraversal, historyTraversal.stopRequested {
            supersededStoppedNavigation = historyTraversal.navigation
        }
        historyTraversal = nil
    }

    func isSupersededStoppedNavigation(_ navigation: WKNavigation?) -> Bool {
        guard let navigation else { return false }
        return supersededStoppedNavigation === navigation
    }

    /// Finishes the stopped traversal after the host has reported its failure.
    /// A retry can now use the same item even while it is the native cursor.
    func provisionalNavigationFailed(_ navigation: WKNavigation?, error: any Error) {
        departure.navigationFailed()
        guard let traversal = historyTraversal, traversal.navigation === navigation else { return }
        historyTraversal = nil
        guard traversal.stopRequested else { return }
        let failure = error as NSError
        let cancelled = failure.domain == NSURLErrorDomain && failure.code == URLError.Code.cancelled.rawValue
        guard cancelled else { return }
        if !traversal.pinnedOriginOnStop { pinStoppedHistory(traversal.step) }
        let current = webView.backForwardList.currentItem
        if let retry = traversal.retryAfterStop,
            stoppedHistory?.wasLeft(at: current) == true || current === traversal.step.origin.currentItem
        {
            _ = goToHistoryEntry(retry)
        }
        enginePage?.host?.navigationReporter?.reportHistory()
    }

    private func pinStoppedHistory(_ step: HistoryStep) {
        history = step.origin
        stoppedHistory = StoppedHistory(
            origin: step.origin, destination: step.destination, current: webView.backForwardList.currentItem)
    }

    // MARK: - Actions - Media

    func mediaActivity() async -> PageMediaActivity? {
        let state = await withCheckedContinuation { continuation in
            webView.requestMediaPlaybackState { continuation.resume(returning: $0) }
        }
        var activity: PageMediaActivity = []
        if state == .playing { activity.insert(.playing) }
        if webView.cameraCaptureState != .none || webView.microphoneCaptureState != .none {
            activity.insert(.capturing)
        }
        if hasVideoInPictureInPicture { activity.insert(.pictureInPicture) }
        return activity
    }

    /// Asks WebKit what media the page runs now, and answers whether that
    /// differs from what it said before.
    func refreshMediaActivity() async -> Bool {
        guard let activity = await mediaActivity(), activity != knownMediaActivity else { return false }
        knownMediaActivity = activity
        return true
    }

    // MARK: - Actions - Closing

    /// Asks the page's beforeunload handlers whether it may close. WebKit runs
    /// them for an embedder close only through `_tryClose`, which answers
    /// immediately when no document in the process needs the event, and
    /// otherwise ends in `webViewDidClose` or a beforeunload panel the person
    /// can decline. Approval leaves the page alive; the caller releases it.
    ///
    /// A page that is `navigating` isn't woken first on iOS. It is in use
    /// already, and waking one whose process has yet to start would start it
    /// only to leave it.
    func prepareToClose(navigating: Bool = false, completion: @escaping @MainActor (Bool) -> Void) {
        guard closeCompletion == nil else {
            completion(false)
            return
        }
        closeCompletion = completion
        #if os(iOS)
            if navigating { tryClose() } else { wakeToClose() }
        #else
            tryClose()
        #endif
    }

    #if os(iOS)
        /// Wakes the page's process, then asks. iOS suspends the process of a
        /// page out of view, as every page is under the tab list, and WebKit
        /// takes one that says nothing for a moment to agree to close. A page
        /// that doesn't wake in a second is asked anyway.
        private func wakeToClose() {
            closeTimeout?.cancel()
            let wake = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                self?.tryClose()
            }
            closeTimeout = wake
            webView.evaluateJavaScript("0") { [weak self] _, _ in
                guard !wake.isCancelled, self?.closeTimeout == wake else { return }
                wake.cancel()
                self?.tryClose()
            }
        }
    #endif

    private func tryClose() {
        let selector = NSSelectorFromString("_tryClose")
        guard webView.responds(to: selector) else { return finishClose(true) }
        typealias TryClose = @convention(c) (AnyObject, Selector) -> Bool
        let tryClose = unsafeBitCast(webView.method(for: selector), to: TryClose.self)
        if tryClose(webView, selector) { finishClose(true) } else { scheduleCloseTimeout() }
    }

    #if os(macOS)
        /// Closes WebKit's page once its owner has let it go, so nothing loads,
        /// commits or plays in it again, whoever still holds the web view. A page
        /// left open keeps running its scripts, and WebKit commits a navigation
        /// to another site in a new process; a web view whose last release lands
        /// during that commit crashes WebKit. WebKit empties the page's history
        /// as it closes, and the core reads that history as the page ends, so the
        /// close waits for the next turn. It holds the web view until the close
        /// returns, so the last release always comes after it.
        func retire() {
            let webView = webView
            Task { @MainActor in
                let selector = NSSelectorFromString("_close")
                guard webView.responds(to: selector) else { return }
                typealias Close = @convention(c) (AnyObject, Selector) -> Void
                unsafeBitCast(webView.method(for: selector), to: Close.self)(webView, selector)
            }
        }
    #endif

    /// Whether the person already answered the question WebKit asks now, for
    /// the navigation Crest asked about first.
    var hasAgreedToLeave: Bool { closeCompletion == nil && departure.hasAgreed }

    /// The person is deciding; a prompt has no time limit.
    func beforeUnloadPanelWillAppear() {
        isAskingToLeave = true
        closeTimeout?.cancel()
    }

    /// Staying ends the close here: WebKit sends nothing more. Leaving still
    /// waits for WebKit's close callback.
    func beforeUnloadPanelDidFinish(leaving: Bool) {
        isAskingToLeave = false
        if leaving { departure.agree() }
        guard closeCompletion != nil else { return }
        guard leaving, !isConfirmingClose else { return finishClose(leaving) }
        scheduleCloseTimeout()
    }

    /// Returns true when the callback answers this port's own close request,
    /// so it must not be treated as the page calling `window.close()`.
    func webViewDidClose() -> Bool {
        guard closeCompletion != nil else { return false }
        confirmClose()
        return true
    }

    /// Makes sure the page's handlers ran. WebKit also reports a page that says
    /// nothing for a twentieth of a second as one that may close. The page
    /// answers a script only once its handlers are done, and one that objects
    /// after all puts its question first.
    private func confirmClose() {
        isConfirmingClose = true
        scheduleCloseTimeout()
        let confirmation = closeTimeout
        webView.evaluateJavaScript("0") { [weak self] _, _ in
            guard let confirmation, !confirmation.isCancelled, self?.closeTimeout == confirmation else { return }
            self?.finishClose(true)
        }
    }

    // A page that stays silent this long goes without its answer.
    private func scheduleCloseTimeout() {
        closeTimeout?.cancel()
        closeTimeout = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            self?.finishClose(true)
        }
    }

    private func finishClose(_ allowed: Bool) {
        closeTimeout?.cancel()
        closeTimeout = nil
        isConfirmingClose = false
        let completion = closeCompletion
        closeCompletion = nil
        completion?(allowed)
    }

}
