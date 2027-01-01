import Observation
import WebKit

/// A web view that tells its page's `WebKitFraudWarning` what WebKit lays over
/// the page and takes away again.
@MainActor
protocol WebKitWarnedWebView: WKWebView {
    var fraudWarning: WebKitFraudWarning? { get set }
}

/// Keeps a page WebKit warns about from being shown before the person chose to
/// visit it. WebKit can load such a page behind its warning, and its Go Back
/// then only takes the warning away when the page has no earlier one. So the
/// page's response waits while the warning stands, and Go Back with nothing to
/// go back to lets the page's owner close it.
///
/// WebKit has no public word for the warning or for the button pressed. The
/// warning is known by its view, and the button by where the web view is
/// headed as the view leaves: still to the page for a visit, and nowhere or to
/// an earlier page for Go Back. Anything that isn't certainly a visit counts
/// as Go Back.
@Observable @MainActor
final class WebKitFraudWarning {
    // MARK: - Types

    /// How far the web view's latest navigation has come.
    private struct Progress {
        var hasStarted = false
        /// Whether WebKit asked to load an address since, which a redirect and
        /// a new navigation both do.
        var hasRequest = false
        var isAnswered = false
        var isIdle: Bool { !hasStarted && !hasRequest }
    }

    /// The main frame's response, which waits for the person.
    private struct Held {
        let proceed: @MainActor () -> Void
        let cancel: @MainActor () -> Void
    }

    /// The warning over the page, or the one that just left it.
    private struct Warning {
        /// Where the web view says it is headed while the warning stands.
        var address: URL?
        /// Whether the navigation it is about has yet to start.
        var awaitsStart = false
        /// Whether the response was answered before the warning came. WebKit
        /// then keeps the page back itself, whichever button the person takes.
        var isHeldByWebKit = false
        var held: Held?
        /// Whether the page is on screen behind the warning.
        var hasCommitted = false
        /// Whether its navigation ended without a document.
        var hasFailed = false
        /// Whether WebKit asked to close the page, as Go Back does where no
        /// page was shown yet.
        var asksToClose = false
        var hasLeft = false
    }

    // MARK: - Variables

    /// Gone once the web view itself goes, which takes a warning with it.
    @ObservationIgnored private weak var webView: WKWebView?
    /// WebKit's view of the warning, while it stands.
    private weak var view: BrowserEngineView?
    /// Whether the warning stands, which shows the web view before its page.
    var isShown: Bool { view != nil }
    @ObservationIgnored private var progress = Progress()
    @ObservationIgnored private var warning: Warning?
    /// Whether the web view ever showed a document.
    @ObservationIgnored private var hasDocument = false
    /// The address WebKit steps back to for Go Back when that isn't where the
    /// person was before, which the web view refuses.
    @ObservationIgnored private var unwantedStep: URL?
    /// The address just refused, which may carry a warning too.
    @ObservationIgnored private var refusedStep: URL?
    /// Closes what shows the page, which has nothing else to show.
    @ObservationIgnored private let close: @MainActor () -> Void

    // MARK: - Initializers

    init(webView: WKWebView, close: @escaping @MainActor () -> Void) {
        self.webView = webView
        self.close = close
        (webView as? any WebKitWarnedWebView)?.fraudWarning = self
    }

    isolated deinit { warning?.held?.cancel() }

    // MARK: - Actions - Warning

    /// WebKit laid `subview` over the page.
    func added(_ subview: BrowserEngineView) {
        // WebKit says it loads the page it warns about, even one already on
        // screen. Otherwise the warning is about a frame in the page.
        guard let webView, subview.isFraudWarning(of: webView), !progress.isIdle || webView.isLoading else { return }
        if let refusedStep, webView.url == refusedStep {
            // Loading a page on screen takes the warning away.
            self.refusedStep = nil
            if progress.isIdle { webView.reload() }
            return
        }
        view = subview
        warning = Warning(
            address: webView.url, awaitsStart: progress.hasRequest,
            isHeldByWebKit: progress.isAnswered && !progress.hasRequest,
            held: warning?.held, hasCommitted: progress.isIdle)
    }

    /// WebKit is about to take `subview` away: the person answered, or another
    /// page covers it.
    func willRemove(_ subview: BrowserEngineView) {
        guard subview === view else { return }
        view = nil
        guard let webView else { return withdraw() }
        warning?.hasLeft = true
        guard let warning else { return }
        if warning.asksToClose { return leave() }
        // What WebKit keeps back ends with a commit or a failure.
        guard !warning.isHeldByWebKit || warning.hasFailed else { return }
        guard isHeadedToWarnedPage(webView) else { return leave() }
        // WebKit takes back the warning's title for the person's answer, right
        // after the view, and keeps it when the view goes for another reason.
        // It answers the script once a load that Go Back stopped has failed.
        let title = webView.title
        webView.evaluateJavaScript("0", in: nil, in: .defaultClient) { [weak self] _ in
            guard let self, let warning = self.warning, warning.hasLeft else { return }
            if warning.hasFailed || self.webView?.title == title { leave() } else { visit() }
        }
    }

    /// WebKit asks to close the page. True when the warning takes care of it.
    func takesClose() -> Bool {
        guard warning != nil else { return false }
        warning?.asksToClose = true
        Task { [weak self] in
            // The page's own script asked: no button took the warning away.
            guard let self, view != nil, warning?.asksToClose == true else { return }
            leave()
        }
        return true
    }

    /// The page goes away, so the response that waits is answered.
    func withdraw() {
        let held = warning?.held
        warning = nil
        held?.cancel()
    }

    // MARK: - Actions - Navigation

    /// Whether WebKit may load `address` in the main frame.
    func allows(_ type: WKNavigationType, to address: URL?) -> Bool {
        // The step back answers for the person before the script does.
        if type == .backForward, let warning, warning.hasLeft, warning.held != nil { leave() }
        if type == .backForward, let unwantedStep, unwantedStep == address {
            refusedStep = unwantedStep
            self.unwantedStep = nil
            return false
        }
        // No redirect follows a response or a failure, so this is another
        // navigation, such as one to a link in the warning.
        if let warning, warning.held != nil || warning.hasFailed || warning.hasCommitted { withdraw() }
        progress.hasRequest = true
        return true
    }

    func started() {
        progress = Progress(hasStarted: true)
        unwantedStep = nil
        if warning?.awaitsStart == true { warning?.awaitsStart = false } else { withdraw() }
    }

    func redirected() {
        progress.hasRequest = false
        warning?.address = webView?.url
    }

    /// Whether the main frame's response waits for the person. `proceed`
    /// answers it once they chose to visit the page, and `cancel` otherwise;
    /// one of them always runs.
    func holds(proceed: @escaping @MainActor () -> Void, cancel: @escaping @MainActor () -> Void) -> Bool {
        guard let warning, !warning.isHeldByWebKit, !warning.hasCommitted else {
            progress.isAnswered = true
            return false
        }
        warning.held?.cancel()
        self.warning?.awaitsStart = false
        self.warning?.address = webView?.url
        self.warning?.held = Held(proceed: proceed, cancel: cancel)
        return true
    }

    func committed() {
        progress = Progress()
        hasDocument = true
        guard let warning, !warning.awaitsStart else { return }
        // WebKit lets a page it keeps back come only for a visit.
        if warning.isHeldByWebKit { return withdraw() }
        guard !warning.hasLeft else {
            self.warning?.hasCommitted = true
            return
        }
        // A page from WebKit's memory comes without a response, and then
        // nothing tells the buttons apart. Loaded again, it waits.
        self.warning = Warning(address: webView?.url, awaitsStart: true)
        webView?.reload()
    }

    /// The latest navigation ended without a document.
    func failed() {
        // Another navigation may have asked already.
        progress = Progress(hasRequest: progress.hasStarted && progress.hasRequest)
        guard let warning, warning.hasLeft || !warning.awaitsStart else { return }
        self.warning?.held = nil
        self.warning?.hasFailed = true
        warning.held?.cancel()
        if warning.isHeldByWebKit, warning.hasLeft { leave() }
    }

    // MARK: - Actions - Answer

    /// Whether the web view still heads to the page the warning is about. Go
    /// Back stops that, and heads to the page before if there is one.
    private func isHeadedToWarnedPage(_ webView: WKWebView) -> Bool {
        guard let warning, let address = warning.address, webView.url == address else { return false }
        // Only a load that waits can still tell a step back to the same address.
        if let earlier = webView.backForwardList.backItem { return warning.held != nil || earlier.url != address }
        return webView.isLoading
    }

    /// The person chose to visit the page.
    private func visit() {
        let held = warning?.held
        warning = nil
        progress.isAnswered = held != nil
        held?.proceed()
    }

    /// Takes the page the warning is about off the screen: back to the page
    /// before it, or closed without one. WebKit has begun a step back of its
    /// own by now, if its list has one, from the page on screen even when the
    /// page warned about never came.
    private func leave() {
        guard let warning, let webView else { return withdraw() }
        let address = warning.address?.withoutFragment
        let list = webView.backForwardList
        let step = list.backItem.flatMap { $0.url == webView.url ? $0 : nil }
        let showsWarnedPage =
            warning.hasCommitted || !hasDocument || list.currentItem?.url.withoutFragment == address
        withdraw()
        guard showsWarnedPage else {
            unwantedStep = step?.url
            return
        }
        guard let earlier = list.backList.last(where: { $0.url.withoutFragment != address }) else {
            unwantedStep = step?.url
            Task { [weak self] in if self?.warning == nil { self?.close() } }
            return
        }
        guard earlier !== step else { return }
        unwantedStep = step?.url
        webView.go(to: earlier)
    }
}

extension URL {
    fileprivate var withoutFragment: URL? {
        var components = URLComponents(url: self, resolvingAgainstBaseURL: true)
        components?.fragment = nil
        return components?.url
    }
}

extension BrowserEngineView {
    /// Whether this is WebKit's warning over `webView`: on the Mac a view
    /// whose own buttons answer to it, and on iOS, where the buttons come with
    /// the window, a scroll view beside the page's.
    fileprivate func isFraudWarning(of webView: WKWebView) -> Bool {
        #if os(macOS)
            var views = subviews
            while let view = views.popLast() {
                if let button = view as? NSButton, button.target === self { return true }
                views += view.subviews
            }
            return false
        #else
            return self is UIScrollView && self !== webView.scrollView
        #endif
    }
}
