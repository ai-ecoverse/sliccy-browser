import UIKit
import WebKit

/// Shows a page's model-owned web view where SwiftUI placed this host.
///
/// SwiftUI can hold two hosts for one page at once, and either can be the one
/// it dismantles first. During an animated replacement it keeps updating the
/// outgoing host after the incoming one claimed the web view; during a removal
/// transition the outgoing view can even build a new host for a page it only
/// now shows. The newest claim shows the web view, and when the host showing
/// it lets go, the web view returns to the newest host still asking for it, so
/// it always ends up in whichever host survives.
///
/// Only a host in a window counts. The cover that shows a page on a folded
/// iPhone Duo can outlive its dismissal out of sight, and still follow the
/// browser: it claims every page shown from then on, often as the last.
///
/// A host only claims while SwiftUI updates it, and takes the web view in its
/// own layout, later in the same frame. Taking it from another host ends the
/// page's focus, and SwiftUI answers a change of focus by reading the window's
/// layout: in the middle of an update that leaves the whole window blank.
@MainActor
final class MobileBrowserWebHostView: UIView {
    // MARK: - Static Variables

    /// Every host that asked for a web view and has not let it go.
    private static let claimants = NSHashTable<MobileBrowserWebHostView>.weakObjects()
    /// The number of claims made so far, which orders them.
    private static var claimCount = 0

    // MARK: - Variables

    private weak var hostedWebView: WKWebView?
    private var viewport = MobileBrowserPageViewport.inline
    /// When this host claimed `hostedWebView`: the newest claim is the largest.
    private var claim = 0
    /// Whether this host has yet to take the web view it claimed. It waits for
    /// its first layout with a size, so the web view goes from one size to the
    /// next, rather than being laid out at none for a frame, which shows its
    /// page narrower for a moment.
    private var awaitsWebView = false
    /// Whether VoiceOver passes this host and its page by. WebKit's content
    /// answers VoiceOver through the web view, which moves between hosts, so
    /// whichever shows it says so for it.
    var hidesFromAccessibility = false {
        didSet {
            accessibilityElementsHidden = hidesFromAccessibility
            applyAccessibility()
        }
    }
    /// The history swipe that moves the page in this host.
    weak var historySwipe: MobileHistorySwipe?

    // MARK: - Actions - Hosting

    /// Claims `webView`, to show it here from this host's next layout. Asking
    /// again for the web view this host already claimed changes nothing, even
    /// when a newer host took it meanwhile: that host shows it until it lets
    /// go.
    func attach(_ webView: WKWebView) {
        guard hostedWebView !== webView else { return }
        detach(stopsLoading: false)
        Self.claimCount &+= 1
        claim = Self.claimCount
        hostedWebView = webView
        Self.claimants.add(self)
        awaitWebView()
    }

    /// Lets go of the web view this host claimed. When it was showing it, the
    /// web view stops loading if `stopsLoading` asks, and moves to the newest
    /// other host that still claims it, or leaves when there is none.
    func detach(stopsLoading: Bool) {
        guard let hostedWebView else { return }
        Self.claimants.remove(self)
        let showsHostedWebView = hostedWebView.superview === self
        if stopsLoading, showsHostedWebView {
            hostedWebView.stopLoading()
        }
        if !handOn(hostedWebView), showsHostedWebView {
            hostedWebView.obscuredContentInsets = .zero
            hostedWebView.setMinimumViewportInset(
                .zero,
                maximumViewportInset: .zero
            )
            hostedWebView.scrollView.contentInset = .zero
            hostedWebView.scrollView.verticalScrollIndicatorInsets = .zero
            hostedWebView.removeFromSuperview()
        }
        awaitsWebView = false
        self.hostedWebView = nil
    }

    /// Has the newest host still asking for `webView` take it, when this one
    /// showed it or was about to. The heir takes it in its own layout, so this
    /// host does not take it out while SwiftUI updates. Returns whether there
    /// is an heir.
    private func handOn(_ webView: WKWebView) -> Bool {
        guard let heir = Self.newestClaimant(of: webView) else { return false }
        if webView.superview === self || awaitsWebView, webView.superview !== heir { heir.awaitWebView() }
        return true
    }

    /// The host that claimed `webView` last, of those in a window that have
    /// not let it go.
    private static func newestClaimant(of webView: WKWebView) -> MobileBrowserWebHostView? {
        claimants.allObjects
            .filter { $0.hostedWebView === webView && $0.window != nil }
            .max { $0.claim < $1.claim }
    }

    /// Asks for a layout to take the claimed web view in.
    private func awaitWebView() {
        awaitsWebView = true
        setNeedsLayout()
    }

    /// Takes the claimed web view once this host is in a window and has a
    /// size, unless a newer host claimed it meanwhile, which hands it back when
    /// it lets go.
    private func takeAwaitedWebView() {
        guard awaitsWebView, window != nil, !bounds.isEmpty, let hostedWebView else { return }
        awaitsWebView = false
        guard Self.newestClaimant(of: hostedWebView) === self else { return }
        show(hostedWebView)
    }

    /// Puts `webView`, which this host claimed, on screen here. The web view
    /// is placed by its frame, not by constraints: for element full screen
    /// WebKit lifts it into a window of its own, which sizes it by frame and
    /// autoresizing mask, and later puts it back here by frame. Constraints
    /// would leave it no size in full screen, and none once it came back.
    private func show(_ webView: WKWebView) {
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.transform = .identity
        addSubview(webView)
        applyViewportInsets()
        applyAccessibility()
    }

    private func applyAccessibility() {
        guard let hostedWebView, hostedWebView.superview === self else { return }
        hostedWebView.accessibilityElementsHidden = hidesFromAccessibility
    }

    /// Asks for the claimed web view as this host comes into a window, and
    /// hands it on as it leaves one.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let hostedWebView else { return }
        if window == nil {
            _ = handOn(hostedWebView)
        } else if hostedWebView.superview !== self {
            awaitWebView()
        }
    }

    // MARK: - Actions - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        takeAwaitedWebView()
        placeHostedWebView()
    }

    /// WebKit puts the web view back here when its page leaves full screen.
    override func didAddSubview(_ subview: UIView) {
        super.didAddSubview(subview)
        guard subview === hostedWebView else { return }
        applyViewportInsets()
    }

    /// Fits the web view this host shows to the host, clear of the viewport's
    /// frame insets. It is placed by bounds and centre rather than frame, which
    /// stay true while a history swipe shifts the page aside.
    private func placeHostedWebView() {
        guard let hostedWebView, hostedWebView.superview === self else { return }
        let frame = pageFrame
        hostedWebView.bounds = CGRect(
            origin: .zero,
            size: CGSize(width: max(frame.width, 0), height: max(frame.height, 0))
        )
        hostedWebView.center = CGPoint(x: frame.midX, y: frame.midY)
    }

    /// Where the page sits in this host, clear of the viewport's frame insets
    /// and unshifted: the edges a history swipe comes in from.
    var pageFrame: CGRect {
        bounds.inset(by: viewport.webViewFrameInsets)
    }

    // MARK: - Actions - History swipe

    /// Moves the page `offset` points sideways while a history swipe follows
    /// the finger, clipping it to this host so it never slides over what sits
    /// beside it. Zero puts it back.
    func shiftPage(by offset: CGFloat) {
        guard let hostedWebView, hostedWebView.superview === self else { return }
        clipsToBounds = true
        hostedWebView.transform = CGAffineTransform(translationX: offset, y: 0)
    }

    /// Stops clipping once a history swipe has settled the page back in place.
    func endPageShift() {
        hostedWebView?.transform = .identity
        clipsToBounds = false
    }

    // MARK: - Actions - Viewport

    /// Whether `viewport` moves the page under the side toolbar or back beside
    /// it, the one change to its width a person watches happen.
    func movesPageAcrossSideToolbar(for viewport: MobileBrowserPageViewport) -> Bool {
        self.viewport.runsUnderSideToolbar != viewport.runsUnderSideToolbar
    }

    func configureViewport(_ viewport: MobileBrowserPageViewport) {
        guard self.viewport != viewport else { return }
        self.viewport = viewport
        applyViewportInsets()
    }

    /// The viewport is applied from the value SwiftUI hands down rather than
    /// from this view's own `safeAreaInsets`. `MobileBrowserPageViewport`
    /// carries the reasoning.
    private func applyViewportInsets() {
        guard let hostedWebView, hostedWebView.superview === self else { return }
        let overlayInsets = viewport.chromeOverlayInsets
        let viewportRange = viewport.viewportRangeInsets
        let scrollView = hostedWebView.scrollView
        let restsAtTop =
            !scrollView.isDragging && !scrollView.isDecelerating
            && scrollView.contentOffset.y <= -scrollView.contentInset.top

        // Keep the WebKit surface full-height so ordinary scrolling content
        // remains visible below Liquid Glass. The content inset extends the
        // scroll range past the bar's edge without changing the web view's
        // frame or the viewport range WebKit reports to fixed, sticky, svh,
        // and lvh layouts.
        placeHostedWebView()
        hostedWebView.setMinimumViewportInset(
            viewportRange.minimum,
            maximumViewportInset: viewportRange.maximum
        )
        hostedWebView.obscuredContentInsets = overlayInsets
        scrollView.contentInsetAdjustmentBehavior = .never
        let topMoves = scrollView.contentInset.top != overlayInsets.top
        scrollView.contentInset = overlayInsets
        scrollView.verticalScrollIndicatorInsets = overlayInsets
        // A page at its top stays there as the bar over it comes and goes.
        if topMoves, restsAtTop { scrollView.contentOffset.y = -overlayInsets.top }
    }
}
