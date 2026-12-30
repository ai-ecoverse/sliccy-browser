import AppKit
import SwiftUI

/// The top edge of the sidebar card that carries the window's own buttons,
/// which keep their place on it wherever it stands: docked, floating, docking
/// and lifting. While the shell's stage slides the card out, away or across
/// the window, they wait off it and show again where it lands.
///
/// The buttons are AppKit's, in the title bar, so they cannot ride in the
/// card's own view tree. A marker along the card's top edge tells the window's
/// chrome each time SwiftUI moves the card, in the same update that draws the
/// card there, and the chrome puts the buttons at the same place on it. They
/// never run on an animation of their own, which would draw them a frame
/// behind the card. Moving them lays the window's title bar out each time,
/// which on every frame of a slide would cost the slide its smoothness.
@MainActor
final class BrowserWindowControlsAnchor {
    // MARK: - Variables

    fileprivate weak var marker: BrowserWindowControlsAnchorView?
    /// The window's chrome, while the card carries the buttons.
    weak var host: BrowserNativeWindowControlsHostView?

    /// How far the shell's stage has the card's layer from where its views
    /// stand, across the window.
    private(set) var slide: CGFloat = 0
    /// Whether the shell's stage is sliding the card between places, while
    /// the buttons wait off it.
    private(set) var isSliding = false
    /// Whether the card is tucked away off the window, as a bar that hides
    /// is, so the buttons hide until it shows again.
    private(set) var isTucked = false
    /// How far above its place the card stands, as the window's top bar does
    /// on its way out or back.
    private(set) var rise: CGFloat = 0

    /// The card's top edge, from its left end to its right, in its window's
    /// coordinates. The buttons ride at whichever end AppKit puts them at
    /// the side of, so a right-to-left window keeps them on the card too.
    var topEdge: CGRect? {
        guard let marker, marker.window != nil else { return nil }
        return marker.convert(marker.bounds, to: nil).offsetBy(dx: slide, dy: 0)
    }

    // MARK: - Actions - Tracking

    fileprivate func markerMoved() {
        host?.anchorMoved()
    }

    // MARK: - Mutators

    /// Tucks the card that carries the buttons away off the window, the
    /// buttons with it, or brings it back.
    func tuck(_ tucked: Bool) {
        guard tucked != isTucked else { return }
        isTucked = tucked
        markerMoved()
    }

    /// Stands the card that carries the buttons `rise` above its place, the
    /// buttons with it, or tucks it away once none of it shows.
    func raise(by rise: CGFloat, tucked: Bool) {
        guard rise != self.rise || tucked != isTucked else { return }
        self.rise = rise
        isTucked = tucked
        markerMoved()
    }

    /// Puts the card's layer `slide` across the window from its views, still
    /// `isSliding` or come to rest. The buttons wait out a slide, so only its
    /// start and its end move them.
    func carry(slide: CGFloat, isSliding: Bool) {
        let moves = slide != self.slide && !isSliding
        let turns = isSliding != self.isSliding
        self.slide = slide
        self.isSliding = isSliding
        if moves || turns { markerMoved() }
    }
}

/// Marks the top edge of the sidebar card for ``BrowserWindowControlsAnchor``.
/// It takes no space, presses or focus.
struct BrowserWindowControlsAnchorMarker: NSViewRepresentable {
    let anchor: BrowserWindowControlsAnchor

    func makeNSView(context: Context) -> BrowserWindowControlsAnchorView {
        let view = BrowserWindowControlsAnchorView()
        view.anchor = anchor
        return view
    }

    func updateNSView(_ nsView: BrowserWindowControlsAnchorView, context: Context) {
        nsView.anchor = anchor
    }

    static func dismantleNSView(_ nsView: BrowserWindowControlsAnchorView, coordinator: Void) {
        nsView.anchor = nil
    }
}

/// Reports every move of the card it stands on. SwiftUI moves the card by
/// moving the views that hold it rather than the marker itself, so the marker
/// follows each of them up to the window.
final class BrowserWindowControlsAnchorView: NSView {
    // MARK: - Variables

    weak var anchor: BrowserWindowControlsAnchor? {
        didSet {
            guard anchor !== oldValue else { return }
            if oldValue?.marker === self { oldValue?.marker = nil }
            anchor?.marker = self
            anchor?.markerMoved()
        }
    }
    private var followedViews: [NSView] = []
    private var frameObservers: [NSObjectProtocol] = []

    // MARK: - Initializers

    isolated deinit {
        frameObservers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Actions - Window

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        followHolders()
        anchor?.markerMoved()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        followHolders()
    }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        anchor?.markerMoved()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        anchor?.markerMoved()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func isAccessibilityElement() -> Bool {
        false
    }

    // MARK: - Actions - Tracking

    /// Follows the frame of every view between the marker and its window, so
    /// a move of any of them reaches the window's chrome as it happens. Out of
    /// a window it follows none.
    private func followHolders() {
        var holders: [NSView] = []
        if let frameView = window?.contentView?.superview {
            var holder = superview
            while let view = holder, view !== frameView {
                holders.append(view)
                holder = view.superview
            }
        }
        guard holders.map(ObjectIdentifier.init) != followedViews.map(ObjectIdentifier.init) else { return }
        frameObservers.forEach(NotificationCenter.default.removeObserver)
        followedViews = holders
        frameObservers = holders.map { view in
            view.postsFrameChangedNotifications = true
            return NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification, object: view, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.anchor?.markerMoved()
                }
            }
        }
    }
}
