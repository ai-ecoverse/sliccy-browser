import AppKit

/// A transparent view over the window whose hover events come from AppKit,
/// with the reveal strip along the edge something hides off: the collapsed
/// sidebar's side, or the edge of a side or bar that hides until pointed at.
///
/// SwiftUI's `.onHover` can miss the transition when the view behind the edge
/// is a live `WKWebView`. `NSTrackingArea` observes the window-level pointer
/// crossing instead, while `hitTest` keeps clicks, scrolling, and page drags
/// owned by the shared reveal button and the web content beneath it.
///
/// The strip reveals only for a pointer that moves onto it. One already resting
/// where the strip appears, as the sidebar it just hid slides away, has not
/// reached for the edge again: Universal Control leaves the pointer parked
/// there after crossing to another Mac. The strip runs along the window's
/// edge, where the window's own resize border takes the pointer's presses but
/// not its tracking.
///
/// Inside the window, the pointer also has to stay on the strip a moment before
/// it counts, for as long as `revealDelay` asks: Appearance's Sidebar hover
/// delay for the sidebar. A pointer passing over the edge on its way to
/// something near it, a control at the side of the page, never brings the
/// sidebar out; with no delay, any pointer reaching the strip does.
///
/// A pointer that leaves the window through the strip's edge counts at once,
/// without the delay, however fast it went or far it goes. AppKit keeps a
/// view's tracking to the view itself, so the view spans the room it watches
/// to see every exit, wherever the pointer last was; a fast move can skip the
/// strip altogether. Where the pointer crossed the window's edge, between where
/// it was last seen inside and where it is now, decides.
@MainActor
final class BrowserEdgeRevealTrackingView: NSView {
    // MARK: - Static Variables

    /// How far past either end of the window's edge a pointer may cross the
    /// line of that edge and still count as leaving through it.
    static let edgeSlack: CGFloat = 24

    // MARK: - Variables

    var onHoverChange: @MainActor @Sendable (Bool) -> Void
    /// How long the pointer stays on the strip, inside the window, before it
    /// counts as reaching for the edge.
    var revealDelay: @MainActor () -> Duration = { .zero }

    private let pointerLocation: @MainActor () -> NSPoint
    /// Covers the strip.
    private var stripTrackingArea: NSTrackingArea?
    /// Covers the window's content, so a pointer leaving the window reports
    /// it wherever it last was, and follows the pointer inside.
    private var windowTrackingArea: NSTrackingArea?
    private var stripWidth: CGFloat = 0
    /// The view's edge the strip lies along: the window's edge that
    /// something hides off.
    private var stripEdge: CGRectEdge = .minXEdge
    /// Where the pointer was last seen in the window, on screen.
    private var lastInside: NSPoint?
    /// Where the pointer rested when the strip appeared, until it moves.
    private var restingPointer: NSPoint?
    /// The reveal waiting for the pointer to stay on the strip.
    private var pendingReveal: Task<Void, Never>?

    private var stripRect: NSRect {
        bounds.divided(atDistance: stripWidth, from: stripEdge).slice
    }

    /// Whether the pointer is on the strip in the key window.
    private var isPointerOnStrip: Bool {
        guard let window, window.isKeyWindow, !isHiddenOrHasHiddenAncestor else { return false }
        return stripRect.contains(convert(window.convertPoint(fromScreen: pointerLocation()), from: nil))
    }

    /// Whether the strip runs along the window's top or bottom edge, so the
    /// pointer crosses it up or down.
    private var isStripAcross: Bool {
        stripEdge == .minYEdge || stripEdge == .maxYEdge
    }

    /// Whether the pointer is out of the key window past the strip's edge,
    /// beside the window give or take ``edgeSlack``.
    private var isPointerPastStrip: Bool {
        guard let window, window.isKeyWindow, !isHiddenOrHasHiddenAncestor else { return false }
        let frame = window.frame
        let location = pointerLocation()
        let along = isStripAcross ? location.x : location.y
        let (alongStart, alongEnd) = isStripAcross ? (frame.minX, frame.maxX) : (frame.minY, frame.maxY)
        guard along >= alongStart - Self.edgeSlack, along <= alongEnd + Self.edgeSlack else { return false }
        return isPast(edgeLine(of: frame), at: location)
    }

    /// Whether the pointer, now out of the key window, crossed the strip's
    /// edge on the way out: the line from where it was last seen inside to
    /// where it is now meets that edge beside the window, give or take
    /// ``edgeSlack``.
    private var hasPointerLeftThroughStripEdge: Bool {
        guard let window, window.isKeyWindow, !isHiddenOrHasHiddenAncestor else { return false }
        let frame = window.frame
        let end = pointerLocation()
        let edge = edgeLine(of: frame)
        guard isPast(edge, at: end) else { return false }
        let start = lastInside ?? end
        // Across the edge's line, and along it, for where the pointer was
        // and where it is.
        let (startAcross, endAcross) = isStripAcross ? (start.y, end.y) : (start.x, end.x)
        let (startAlong, endAlong) = isStripAcross ? (start.x, end.x) : (start.y, end.y)
        let crossing =
            startAcross == endAcross
            ? endAlong : startAlong + (edge - startAcross) / (endAcross - startAcross) * (endAlong - startAlong)
        let (alongStart, alongEnd) = isStripAcross ? (frame.minX, frame.maxX) : (frame.minY, frame.maxY)
        return crossing >= alongStart - Self.edgeSlack && crossing <= alongEnd + Self.edgeSlack
    }

    /// Whether the pointer rests on the strip, or is out past the window's
    /// edge beside it.
    private var isPointerReachingForStrip: Bool {
        isPointerOnStrip || isPointerPastStrip
    }

    // MARK: - Initializers

    init(
        pointerLocation: @escaping @MainActor () -> NSPoint = { NSEvent.mouseLocation },
        onHoverChange: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        self.pointerLocation = pointerLocation
        self.onHoverChange = onHoverChange
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Hover

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        cancelPendingReveal()
        lastInside = nil
        restingPointer = window == nil ? nil : pointerLocation()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in [stripTrackingArea, windowTrackingArea].compactMap(\.self) {
            removeTrackingArea(area)
        }
        let strip = NSTrackingArea(
            rect: stripRect, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self)
        let window = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self)
        addTrackingArea(strip)
        addTrackingArea(window)
        stripTrackingArea = strip
        windowTrackingArea = window
    }

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === stripTrackingArea else {
            lastInside = pointerLocation()
            // Back in the window away from the strip, the pointer that left
            // through the edge has stopped reaching for it.
            if !isPointerOnStrip { reportHover(false) }
            return
        }
        revealIfPointerMoved()
    }

    override func mouseMoved(with event: NSEvent) {
        lastInside = pointerLocation()
        if isPointerOnStrip { revealIfPointerMoved() }
    }

    override func mouseExited(with event: NSEvent) {
        // Out of the window through the strip's edge, the pointer was
        // reaching for what hides there, which comes out at once.
        let isLeaving = event.trackingArea === windowTrackingArea
        let reachedForEdge = isLeaving ? hasPointerLeftThroughStripEdge : isPointerPastStrip
        if isLeaving { lastInside = nil }
        guard reachedForEdge || !isLeaving else { return }
        restingPointer = nil
        cancelPendingReveal()
        reportHover(reachedForEdge)
    }

    func reportHover(_ isHovering: Bool) {
        onHoverChange(isHovering)
    }

    /// Starts the wait for a pointer that moved onto the strip, or reveals at
    /// once without one. Moving along the strip keeps the wait going; leaving
    /// it ends the wait.
    private func revealIfPointerMoved() {
        if let restingPointer {
            guard pointerLocation() != restingPointer else { return }
            self.restingPointer = nil
        }
        guard pendingReveal == nil else { return }
        let delay = revealDelay()
        guard delay > .zero else {
            if isPointerReachingForStrip { reportHover(true) }
            return
        }
        pendingReveal = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            pendingReveal = nil
            guard isPointerReachingForStrip else { return }
            reportHover(true)
        }
    }

    private func cancelPendingReveal() {
        pendingReveal?.cancel()
        pendingReveal = nil
    }

    /// Where the strip's edge of the window `frame` lies on screen, across
    /// it: its x for a side's edge, its y for the top's or the bottom's.
    private func edgeLine(of frame: NSRect) -> CGFloat {
        if stripEdge == .minXEdge { return frame.minX }
        if stripEdge == .maxXEdge { return frame.maxX }
        return stripEdge == .minYEdge ? frame.minY : frame.maxY
    }

    /// Whether `location` on screen lies out past the strip's edge, at
    /// `edge` across it.
    private func isPast(_ edge: CGFloat, at location: NSPoint) -> Bool {
        let across = isStripAcross ? location.y : location.x
        return stripEdge == .minXEdge || stripEdge == .minYEdge ? across < edge : across > edge
    }

    // MARK: - Mutators

    /// Sets the strip's width and the view's edge it lies along.
    func setStrip(width: CGFloat, along edge: CGRectEdge) {
        guard width != stripWidth || edge != stripEdge else { return }
        stripWidth = width
        stripEdge = edge
        updateTrackingAreas()
    }
}
