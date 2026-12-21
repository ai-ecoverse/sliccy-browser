import AppKit
import QuartzCore
import SwiftUI

/// The native view behind ``BrowserShellStage``: the page's hosting view, and
/// above it the sidebar's, on a carrier whose layer slides it.
///
/// Core Animation plays the sidebar's slide on the carrier's layer, drawn
/// from the stage's own springs, at the display's full rate; the sidebar's
/// views keep the frames SwiftUI gave them where it shows, so nothing inside
/// it is laid out or redrawn while it moves. Each frame of the stage's clock
/// fits the page to its new width. The window's buttons, which ride on the
/// sidebar's card, wait out the slide and come back where it lands.
@MainActor
final class BrowserShellStageView<Page: View, Sidebar: View, PageBar: View>: NSView {
    // MARK: - Types

    private typealias SidebarRoot = BrowserShellStageSidebar<Sidebar>
    private typealias PageBarRoot = BrowserShellStagePageBar<PageBar>

    // MARK: - Static Variables

    /// The key of the sidebar's slide among the carrier layer's animations.
    private static var slideKey: String { "slide" }

    // MARK: - Variables

    private let pageHost: NSHostingView<Page>
    /// Carries the sidebar's slide on its layer.
    private let sidebarCarrier = Carrier()
    private let sidebarHost: BrowserShellStageRegionHostingView<SidebarRoot>
    /// The window's bar along the page's top, over the page and the sidebar.
    private let pageBarHost: BrowserShellStageRegionHostingView<PageBarRoot>
    /// The height of the bar along the page's top that takes clicks.
    var pageBarHeight: CGFloat = 0 {
        didSet { if pageBarHeight != oldValue { needsLayout = true } }
    }
    /// The buttons the sidebar's card carries.
    weak var windowControls: BrowserWindowControlsAnchor?
    /// Whether the stage's views keep out of the pointer's and VoiceOver's
    /// way. The stage turns them away itself: SwiftUI's own modifiers around
    /// it would reach into each hosting view and move its native views.
    var isInert: @MainActor () -> Bool = { false }
    private var placement: BrowserShellStagePlacement?
    private var liesOnLeft = true
    /// The place the sidebar draws itself in: where it shows, or last showed.
    private var drawn = BrowserSidebarPresentation.floating
    private var edge: HorizontalEdge
    private var sidebar: Sidebar
    /// The widths the page leaves the sidebar along the window's left and
    /// right, on their way to the placement's: one of them, but for a sidebar
    /// crossing the window.
    private var leftReserve = BrowserShellStageSpring(0)
    private var rightReserve = BrowserShellStageSpring(0)
    /// How far the sidebar stands out past its edge, on its way to the
    /// placement's.
    private var retreat = BrowserShellStageSpring(0)
    /// How far the sidebar stands from its place, across the window, while
    /// it crosses to the other side.
    private var crossing = BrowserShellStageSpring(0)
    private var link: CADisplayLink?
    private lazy var frameTarget = FrameTarget(stage: self)

    // MARK: - Initializers

    init(page: Page, sidebar: Sidebar, pageBar: @escaping (Anchor<CGRect>?) -> PageBar, edge: HorizontalEdge) {
        self.sidebar = sidebar
        self.edge = edge
        pageHost = NSHostingView(rootView: page)
        sidebarHost = BrowserShellStageRegionHostingView(
            rootView: SidebarRoot(edge: edge, presentation: .floating, look: nil, content: sidebar))
        pageBarHost = BrowserShellStageRegionHostingView(rootView: PageBarRoot(content: pageBar))
        super.init(frame: .zero)
        // The stage sizes each hosting view; none measures itself or keeps
        // out of the window's safe area.
        pageHost.sizingOptions = []
        pageHost.safeAreaRegions = []
        sidebarHost.sizingOptions = []
        sidebarHost.safeAreaRegions = []
        pageBarHost.sizingOptions = []
        pageBarHost.safeAreaRegions = []
        sidebarHost.autoresizingMask = [.width, .height]
        sidebarCarrier.wantsLayer = true
        sidebarCarrier.addSubview(sidebarHost)
        addSubview(pageHost)
        addSubview(sidebarCarrier)
        addSubview(pageBarHost)
    }

    required init?(coder: NSCoder) { nil }

    isolated deinit {
        link?.invalidate()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? {
        isInert() ? nil : super.hitTest(point)
    }

    override func accessibilityChildren() -> [Any]? {
        isInert() ? [] : super.accessibilityChildren()
    }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        arrange(at: CACurrentMediaTime())
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopClock() }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    // MARK: - Actions - Content

    /// Gives the page's, the sidebar's and the page bar's hosting views their
    /// views.
    func show(page: Page, sidebar: Sidebar, pageBar: @escaping (Anchor<CGRect>?) -> PageBar) {
        pageHost.rootView = page
        pageBarHost.rootView = PageBarRoot(content: pageBar)
        self.sidebar = sidebar
        drawSidebar()
    }

    private func drawSidebar(look: Animation? = nil) {
        sidebarHost.rootView = SidebarRoot(edge: edge, presentation: drawn, look: look, content: sidebar)
    }

    /// Sends the page and the sidebar to `placement`, along `motion`'s spring
    /// for the move, or there at once without one. The sidebar's view keeps
    /// the place it shows in; its layer carries it away and back.
    func place(
        _ placement: BrowserShellStagePlacement, direction: LayoutDirection, motion: BrowserShellStageMotion?
    ) {
        let now = CACurrentMediaTime()
        let previous = self.placement
        let onLeft = placement.liesOnLeft(in: direction)
        let standing = sidebarOrigin(at: now)
        let slideMoves = (liesOnLeft, retreat.target, retreat.settlesAt, crossing.target, crossing.settlesAt)
        self.placement = placement
        let spring = previous.flatMap { previous in
            previous != placement ? motion?.spring(from: previous, to: placement) : nil
        }
        let crosses = previous != nil && onLeft != liesOnLeft
        liesOnLeft = onLeft
        let drawn = placement.drawnPresentation(lastShown: self.drawn)
        if drawn != self.drawn || edge != placement.edge {
            // A sidebar away past its edge stays all the way out in its new
            // place, so none of it shows before it moves.
            if retreat.target > 0, !retreat.isMoving {
                retreat = BrowserShellStageSpring(placement.region(drawnAs: drawn))
            }
            // A sidebar in view takes its new look along the move, as it
            // docks or lifts; one out of view takes it at once.
            let staysInView = previous?.presentation.showsSidebar == true && placement.presentation.showsSidebar
            self.drawn = drawn
            edge = placement.edge
            drawSidebar(look: staysInView ? spring.map { Animation.spring($0) } : nil)
        }
        leftReserve.move(to: onLeft ? placement.reserve : 0, at: now, along: spring)
        rightReserve.move(to: onLeft ? 0 : placement.reserve, at: now, along: spring)
        retreat.move(to: placement.retreat(drawnAs: drawn), at: now, along: spring)
        if crosses {
            // A sidebar in view crosses the window from where it stands; one
            // put away goes to its new side at once.
            let shows = placement.presentation.showsSidebar
            crossing = BrowserShellStageSpring(
                spring != nil && shows ? standing - placeOrigin - retreatSlide(at: now) : 0)
            crossing.move(to: 0, at: now, along: spring)
        }
        // A slide changes with its springs, and turns around with the side.
        if slideMoves != (liesOnLeft, retreat.target, retreat.settlesAt, crossing.target, crossing.settlesAt) {
            playSlide(from: now)
        }
        // This update reaches the screen a frame from now, already moving.
        arrange(at: spring == nil ? now : now + frameInterval)
        if isMoving { startClock() }
    }

    /// Whether the page or the sidebar is on its way somewhere.
    private var isMoving: Bool {
        leftReserve.isMoving || rightReserve.isMoving || retreat.isMoving || crossing.isMoving
    }

    /// The left end of the sidebar's place, along the window.
    private var placeOrigin: CGFloat {
        liesOnLeft ? 0 : bounds.width - (placement?.region(drawnAs: drawn) ?? 0)
    }

    /// How far the sidebar stands out past its edge at `time`, across the
    /// window.
    private func retreatSlide(at time: TimeInterval) -> CGFloat {
        retreat.value(at: time) * (liesOnLeft ? -1 : 1)
    }

    /// How far the sidebar stands from its place at `time`, across the
    /// window.
    private func slide(at time: TimeInterval) -> CGFloat {
        retreatSlide(at: time) + crossing.value(at: time)
    }

    /// Where the sidebar's left end stands along the window at `time`.
    private func sidebarOrigin(at time: TimeInterval) -> CGFloat {
        placeOrigin + slide(at: time)
    }

    /// The time between two frames of the window's display.
    private var frameInterval: TimeInterval {
        1 / Double(max(60, window?.screen?.maximumFramesPerSecond ?? 60))
    }

    /// Puts the page and the sidebar where they stand at `time`.
    private func arrange(at time: TimeInterval) {
        let size = bounds.size
        let left = leftReserve.value(at: time)
        let area = NSRect(
            x: left, y: 0, width: max(0, size.width - left - rightReserve.value(at: time)), height: size.height)
        // A fractional sidebar width can leave the page and its bar between backing pixels.
        let pageFrame = backingAlignedRect(area, options: .alignAllEdgesNearest)
        if pageHost.frame != pageFrame { pageHost.frame = pageFrame }
        if pageBarHost.frame != pageFrame { pageBarHost.frame = pageFrame }
        let barHeight = min(pageBarHeight, pageFrame.height)
        pageBarHost.hitRegion = NSRect(
            x: 0, y: pageBarHost.isFlipped ? 0 : pageFrame.height - barHeight, width: pageFrame.width,
            height: barHeight)
        if sidebarCarrier.frame != bounds { sidebarCarrier.frame = bounds }

        let region = placement?.region(drawnAs: drawn) ?? 0
        let isPutAway = retreat.target > 0
        sidebarHost.hitRegion =
            isPutAway
            ? .zero
            : NSRect(x: placeOrigin, y: 0, width: region, height: size.height)
        // A put-away sidebar keeps its place and its laid-out rows, hidden,
        // so it comes out again without building them.
        let isAway = isPutAway && !retreat.isMoving
        if sidebarCarrier.isHidden != isAway { sidebarCarrier.isHidden = isAway }

        let slide = slide(at: time)
        let isSliding = retreat.isMoving || crossing.isMoving
        sidebarCarrier.slidingCard =
            isSliding ? NSRect(x: placeOrigin + slide, y: 0, width: region, height: size.height) : nil
        // The layer rests where the slide ends; the slide plays over it.
        let rest = CATransform3DMakeTranslation(self.slide(at: .infinity), 0, 0)
        if let layer = sidebarCarrier.layer, !CATransform3DEqualToTransform(layer.sublayerTransform, rest) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.sublayerTransform = rest
            CATransaction.commit()
        }
        windowControls?.carry(slide: slide, isSliding: isSliding)
    }

    /// Hands the sidebar's slide to Core Animation, from `time` until it
    /// settles, drawn from the stage's springs a display frame apart. The
    /// render server plays it at the display's full rate, which the system
    /// does not always give a clock in the app, as with a 120 Hz display
    /// beside a 60 Hz one. A new slide starts where the last one stands.
    private func playSlide(from time: TimeInterval) {
        guard let layer = sidebarCarrier.layer else { return }
        guard let end = [retreat.settlesAt, crossing.settlesAt].compactMap({ $0 }).max(), end > time else {
            layer.removeAnimation(forKey: Self.slideKey)
            return
        }
        let step = frameInterval
        let steps = Int(((end - time) / step).rounded(.up))
        let slide = CAKeyframeAnimation(keyPath: "sublayerTransform.translation.x")
        slide.values = (0...steps).map { self.slide(at: min(end, time + Double($0) * step)) }
        slide.duration = Double(steps) * step
        slide.beginTime = layer.convertTime(time, from: nil)
        slide.fillMode = .backwards
        let rate = Float(1 / step)
        slide.preferredFrameRateRange = CAFrameRateRange(minimum: rate / 2, maximum: rate, preferred: rate)
        layer.add(slide, forKey: Self.slideKey)
    }

    // MARK: - Actions - Clock

    private func startClock() {
        guard link == nil, window != nil else { return }
        let link = displayLink(target: frameTarget, selector: #selector(FrameTarget.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func stopClock() {
        link?.invalidate()
        link = nil
    }

    fileprivate func tick(_ link: CADisplayLink) {
        let time = link.targetTimestamp
        leftReserve.settle(at: time)
        rightReserve.settle(at: time)
        retreat.settle(at: time)
        crossing.settle(at: time)
        arrange(at: time)
        if !isMoving { stopClock() }
    }

    /// Holds the sidebar's hosting view and takes no hits of its own, so the
    /// page beside the sidebar gets them.
    ///
    /// While the stage slides the card, the card's views stand where it is
    /// going, not where it shows: the carrier then takes a press on the card
    /// itself and drops it, rather than handing it to a control the card is
    /// not over, and leaves the rest of the window to the page.
    private final class Carrier: NSView {
        // MARK: - Variables

        /// Where the card shows across the stage while it slides; nil at rest.
        var slidingCard: NSRect?

        // MARK: - Actions - Presses

        override var mouseDownCanMoveWindow: Bool { false }

        override func hitTest(_ point: NSPoint) -> NSView? {
            if let slidingCard {
                return slidingCard.contains(point) ? self : nil
            }
            let hit = super.hitTest(point)
            return hit === self ? nil : hit
        }

        override func mouseDown(with event: NSEvent) {}

        override func rightMouseDown(with event: NSEvent) {}
    }

    /// The run loop retains the display link and its target, never the stage.
    @MainActor
    private final class FrameTarget: NSObject {
        weak var stage: BrowserShellStageView?

        init(stage: BrowserShellStageView) { self.stage = stage }

        @objc func tick(_ link: CADisplayLink) {
            stage?.tick(link)
        }
    }
}
