import AppKit
import SwiftUI

/// One piece of the layout editor's canvas: a plate, and on it a SwiftUI view
/// of `Content` in a hosting view of its own, which the canvas lays out on the
/// grid and moves on Core Animation. A cell given nothing to draw is only its
/// plate.
///
/// The cell lies where its frame puts it, where its content is laid out once.
/// A move glides the cell from where it showed, and a change of size grows or
/// shrinks its plate from the size it showed, both on the render server at
/// the display's full rate, so nothing in it is laid out or drawn again while
/// it moves.
@MainActor
final class BrowserLayoutEditorCell<Content: View>: NSView, BrowserInertCovering {
    // MARK: - Types

    /// A hosting view the pointer passes over: what it draws stands for a
    /// control rather than being one, so nothing in it hovers or presses.
    private final class Host: NSHostingView<Content> {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func addTrackingArea(_ trackingArea: NSTrackingArea) {}
        override func updateTrackingAreas() {}
        override func mouseEntered(with event: NSEvent) {}
        override func mouseExited(with event: NSEvent) {}
        override func mouseMoved(with event: NSEvent) {}
        override func cursorUpdate(with event: NSEvent) {}
        // Its tooltips are the canvas's, which names the piece: those of
        // what it draws cover nothing. AppKit removes each by its tag, so
        // each still gets one.
        override func addToolTip(_ rect: NSRect, owner: Any, userData data: UnsafeMutableRawPointer?) -> ToolTipTag {
            super.addToolTip(.zero, owner: owner, userData: data)
        }
        override func addTrackingRect(
            _ rect: NSRect, owner: Any, userData data: UnsafeMutableRawPointer?, assumeInside flag: Bool
        ) -> TrackingRectTag {
            super.addTrackingRect(.zero, owner: owner, userData: data, assumeInside: false)
        }
        // Nor does the keyboard reach inside it.
        override var acceptsFirstResponder: Bool { false }
        override var canBecomeKeyView: Bool { false }
    }

    // MARK: - Static Variables

    private static var glideKey: String { "layout-editor-glide" }
    private static var sizeKey: String { "layout-editor-size" }
    private static var centerKey: String { "layout-editor-center" }
    private static var fadeKey: String { "layout-editor-fade" }
    private static var tintKey: String { "layout-editor-tint" }
    private static var shakeKey: String { "layout-editor-shake" }
    /// The room between the plate and the ring round it while the piece is
    /// selected, and how thick the ring is.
    static var ringGap: CGFloat { 3 }
    static var ringWidth: CGFloat { 2 }

    // MARK: - Variables

    /// What the cell draws takes no pointer or key: the monitors of the
    /// views inside it stand down, as they do under the editor.
    let isInert: @MainActor () -> Bool = { true }
    /// What the content rests on, which clips it to the cell's corners.
    private let plate = NSView()
    /// The plate's fill and edge, `plateInset` in from the cell.
    private let wash = NSView()
    private let plateInset: CGFloat
    /// How far past that the fill and its edge reach, as the outline of a
    /// group does round the plates of its buttons.
    private let washOutset: CGFloat
    /// The dashed outline round a group that holds nothing, which the cell
    /// draws itself, so it grows and shrinks with the plate.
    private let outline = CAShapeLayer()
    /// The corners the plate is rounded to.
    private var plateRadius: CGFloat = 0
    /// The ring round the plate while the piece is selected: outside it,
    /// over everything the cell draws, so what the piece shows keeps its
    /// size and nothing in it covers the ring.
    private let ring = NSView()
    /// Whether the ring runs just inside the plate's edge instead, as a
    /// button's in a group does, whose neighbours and the group's grip stand
    /// too close for one outside it.
    var ringsInside = false {
        didSet {
            guard ringsInside != oldValue else { return }
            roundRing()
            fitHost()
        }
    }
    private var ringReach: CGFloat { ringsInside ? 0 : Self.ringGap + Self.ringWidth }
    private var host: Host?
    /// Which way the layer's y runs against the canvas's.
    var direction: CGFloat = 1
    /// The glide under way: how far from where the cell lies it began, how
    /// fast it moved then, how long it lasts, and along what.
    private var gliding: (offset: CGSize, velocity: CGSize, duration: TimeInterval, spring: Spring)?
    /// The change of size under way: how far from its size the plate began,
    /// how long it lasts, and along what.
    private var sizing: (offset: CGSize, duration: TimeInterval, spring: Spring)?
    /// Whether the cell is fading away, to be taken out once it has.
    private(set) var isLeaving = false
    /// Whether what the cell draws keeps the largest size it has had since
    /// this was set, or the size it has where the cell centers it, so a change
    /// of the cell's size never lays it out again while a piece is carried or
    /// sized; the plate clips it to the cell.
    var holdsContent = false {
        didSet { if holdsContent != oldValue { fitHost() } }
    }
    /// Whether what the cell draws stands in the middle of the plate whatever
    /// their sizes, as a button's icon and an empty group's plus do, rather
    /// than against its top leading corner.
    var centersContent = false {
        didSet { if centersContent != oldValue { fitHost() } }
    }
    /// Whether what the cell draws shows on its plate.
    var showsContent = true {
        didSet { host?.alphaValue = showsContent ? 1 : 0 }
    }
    /// How tall what the cell draws is laid out, against the plate's top,
    /// while its edge follows a grabber: as tall as every row it shows, the
    /// plate covering those past its edge. Nil, as tall as the plate.
    var heldHeight: CGFloat? {
        didSet { if heldHeight != oldValue { fitHost() } }
    }

    /// Whether the plate clips what the cell draws to the cell. A piece
    /// whose badge stands over its corner, as the Library's does, draws past
    /// it.
    var clipsContent = true {
        didSet { plate.layer?.masksToBounds = clipsContent }
    }

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    /// A cell drawing `content`, or nothing yet, its plate `plateInset` in
    /// from its edges, and the plate's fill `washOutset` past that.
    init(content: Content?, plateInset: CGFloat = 0, washOutset: CGFloat = 0) {
        self.plateInset = plateInset
        self.washOutset = washOutset
        super.init(frame: .zero)
        wantsLayer = true
        plate.wantsLayer = true
        plate.layer?.masksToBounds = true
        plate.layer?.cornerCurve = .continuous
        plate.autoresizingMask = [.width, .height]
        addSubview(plate)
        wash.wantsLayer = true
        wash.layer?.cornerCurve = .continuous
        plate.addSubview(wash)
        outline.fillColor = nil
        outline.lineWidth = BrowserPinnedTabPlace.outline.lineWidth
        outline.lineDashPattern = BrowserPinnedTabPlace.outline.dash.map { NSNumber(value: Double($0)) }
        wash.layer?.addSublayer(outline)
        ring.wantsLayer = true
        ring.layer?.cornerCurve = .continuous
        ring.layer?.borderWidth = Self.ringWidth
        ring.isHidden = true
        addSubview(ring)
        round(BrowserLayoutPlan.plateRadius)
        if let content { show(content) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        fitHost()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        outline.contentsScale = window?.backingScaleFactor ?? outline.contentsScale
    }

    // MARK: - Actions - Input

    /// The canvas takes every press itself.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: - Actions - Drawing

    /// Draws `content` instead.
    func show(_ content: Content) {
        guard host == nil else {
            host?.rootView = content
            return
        }
        let host = Host(rootView: content)
        // The cell sizes the hosting view; nothing in it measures itself or
        // keeps out of the window's safe area.
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.wantsLayer = true
        host.alphaValue = showsContent ? 1 : 0
        plate.addSubview(host)
        self.host = host
        fitHost()
    }

    /// Rounds the plate's corners `radius`, and the cell's, which clips
    /// what it draws, the plate's inset wider.
    func round(_ radius: CGFloat) {
        guard radius != plateRadius else { return }
        plateRadius = radius
        outline.path = outlinePath(in: wash.bounds.size)
        plate.layer?.cornerRadius = radius + plateInset
        wash.layer?.cornerRadius = radius + washOutset
        roundRing()
    }

    private func roundRing() {
        ring.layer?.cornerRadius = plateRadius + ringReach
    }

    /// Rings the plate in `color`, or takes the ring away for nil.
    func ring(_ color: CGColor?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.layer?.borderColor = color
        CATransaction.commit()
        ring.isHidden = color == nil
    }

    /// Outlines the plate in dashes of `color`, or takes the outline away for
    /// nil.
    func outline(_ color: CGColor?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.strokeColor = color
        CATransaction.commit()
    }

    /// Tints the plate `color`, edged `border` wide in `borderColor`, fading
    /// from the tint it shows when `animated`.
    func tint(_ color: CGColor, border: CGFloat = 0, borderColor: CGColor? = nil, animated: Bool) {
        guard let layer = wash.layer else { return }
        let shown = layer.presentation()?.backgroundColor ?? layer.backgroundColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.backgroundColor = color
        layer.borderWidth = border
        layer.borderColor = borderColor
        CATransaction.commit()
        guard animated, let shown, shown != color else { return }
        let fade = CABasicAnimation(keyPath: "backgroundColor")
        fade.fromValue = shown
        fade.toValue = color
        fade.duration = CrestMotion.hoverTransition
        layer.add(fade, forKey: Self.tintKey)
    }

    /// Lifts the cell off the canvas with a shadow, or sets it down.
    func elevate(_ isElevated: Bool) {
        guard let layer else { return }
        let elevation = CrestElevation.liftedPiece
        layer.shadowColor = NSColor(elevation.color).cgColor
        layer.shadowOpacity = isElevated ? Float(elevation.opacity) : 0
        layer.shadowRadius = isElevated ? elevation.radius : 0
        layer.shadowOffset = CGSize(width: 0, height: isElevated ? -elevation.y * direction : 0)
    }

    // MARK: - Actions - Moving

    /// Shakes the cell side to side where it shows, as the design system
    /// shakes what meets a boundary: its piece keeps what a drag would take.
    /// Where `contents`, only what it draws shakes, its plate kept still,
    /// as pins that hold their piece up do.
    func shake(contents: Bool = false) {
        guard let layer = contents ? host?.layer : layer else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = [CGFloat.zero] + CrestBoundaryShake.swings
        animation.duration = CrestMotion.boundaryShakeTransition
        animation.calculationMode = .cubic
        animation.isAdditive = true
        layer.add(animation, forKey: Self.shakeKey)
    }

    /// Where the cell shows at `time`: its frame, away by its glide, as large
    /// as its plate shows.
    func shownFrame(at time: TimeInterval = CACurrentMediaTime()) -> CGRect {
        let offset = shownGlide(at: time).offset
        let size = shownSize(at: time)
        return CGRect(
            x: frame.minX + offset.width, y: frame.minY + offset.height, width: frame.width + size.width,
            height: frame.height + size.height)
    }

    /// Lays the cell at `frame`. Along `spring`, it glides there from where
    /// it shows, its plate growing or shrinking to the new size; without one it lies there at once, or, already lying there,
    /// carries on with any glide to it.
    func lie(at frame: CGRect, along spring: Spring?, step: TimeInterval) {
        if spring == nil, self.frame == frame { return }
        let shown = shownFrame()
        let velocity = shownGlide(at: CACurrentMediaTime()).velocity
        if self.frame != frame { self.frame = frame }
        guard let spring else { return settle() }
        glide(
            from: CGSize(width: shown.minX - frame.minX, height: shown.minY - frame.minY), velocity: velocity,
            along: spring, step: step)
        resize(
            from: CGSize(width: shown.width - frame.width, height: shown.height - frame.height), along: spring,
            step: step)
    }

    /// Moves the cell to `origin` at once, carrying on with any glide. The
    /// view's own layer never animates the move, and the window draws it
    /// with the frame, so no transaction forces a pass of its own.
    func follow(to origin: CGPoint) {
        guard frame.origin != origin else { return }
        setFrameOrigin(origin)
    }

    /// Fades the cell in from nothing, grown from `CrestMotion.entranceScale`
    /// of its size unless it `reducesMotion`.
    func enter(step: TimeInterval, reducesMotion: Bool) {
        fade(from: 0, to: 1, step: step)
        guard !reducesMotion else { return }
        let spring = CrestMotion.collectionSpring
        let shrunk = CGSize(
            width: -frame.width * (1 - CrestMotion.entranceScale),
            height: -frame.height * (1 - CrestMotion.entranceScale))
        glide(
            from: CGSize(width: -shrunk.width / 2, height: -shrunk.height / 2), velocity: .zero, along: spring,
            step: step)
        resize(from: shrunk, along: spring, step: step)
    }

    /// Fades the cell away and takes it out once it has gone.
    func leave(step: TimeInterval) {
        guard !isLeaving else { return }
        isLeaving = true
        fade(from: layer?.presentation()?.opacity ?? 1, to: 0, step: step)
        DispatchQueue.main.asyncAfter(deadline: .now() + CrestMotion.collectionSpring.settlingDuration) { [weak self] in
            self?.removeFromSuperview()
        }
    }

    private func glide(from offset: CGSize, velocity: CGSize, along spring: Spring, step: TimeInterval) {
        guard let layer else { return }
        // A frame out of reach, such as no room at all, has no way to glide.
        guard [offset.width, offset.height, velocity.width, velocity.height].allSatisfy(\.isFinite) else {
            return settleGlide()
        }
        guard abs(offset.width) > 0.25 || abs(offset.height) > 0.25 else { return settleGlide() }
        let duration = max(
            spring.settlingDuration,
            spring.settlingDuration(target: -offset.width, initialVelocity: velocity.width, epsilon: 0.1),
            spring.settlingDuration(target: -offset.height, initialVelocity: velocity.height, epsilon: 0.1))
        gliding = (offset, velocity, duration, spring)
        let direction = direction
        let animation = BrowserStagePiece.motion("position", on: layer, lasting: duration, step: step) {
            let x = offset.width + spring.value(target: -offset.width, initialVelocity: velocity.width, time: $0)
            let y = offset.height + spring.value(target: -offset.height, initialVelocity: velocity.height, time: $0)
            return NSValue(point: CGPoint(x: x, y: y * direction))
        }
        animation.isAdditive = true
        layer.add(animation, forKey: Self.glideKey)
    }

    private func resize(from offset: CGSize, along spring: Spring, step: TimeInterval) {
        guard let layer = plate.layer else { return }
        guard offset.width.isFinite, offset.height.isFinite else { return settleSize() }
        guard abs(offset.width) > 0.25 || abs(offset.height) > 0.25 else { return settleSize() }
        let duration = spring.settlingDuration
        sizing = (offset, duration, spring)
        let animation = BrowserStagePiece.motion("bounds.size", on: layer, lasting: duration, step: step) {
            let progress = spring.value(target: CGFloat(1), time: $0)
            return NSValue(size: CGSize(width: offset.width * (1 - progress), height: offset.height * (1 - progress)))
        }
        animation.isAdditive = true
        layer.add(animation, forKey: Self.sizeKey)
        wash.layer?.add(animation, forKey: Self.sizeKey)
        ring.layer?.add(animation, forKey: Self.sizeKey)
        if outline.strokeColor != nil {
            let settled = wash.bounds.size
            let tracing = BrowserStagePiece.motion("path", on: outline, lasting: duration, step: step) {
                let left = 1 - spring.value(target: CGFloat(1), time: $0)
                return outlinePath(
                    in: CGSize(
                        width: settled.width + offset.width * left, height: settled.height + offset.height * left))
            }
            outline.add(tracing, forKey: Self.sizeKey)
        }
        guard centersContent, let layer = host?.layer else { return }
        // Its middle stays the plate's as the plate grows or shrinks.
        let centering = BrowserStagePiece.motion("position", on: layer, lasting: duration, step: step) {
            let progress = spring.value(target: CGFloat(1), time: $0)
            return NSValue(
                point: CGPoint(x: offset.width / 2 * (1 - progress), y: offset.height / 2 * (1 - progress)))
        }
        centering.isAdditive = true
        layer.add(centering, forKey: Self.centerKey)
    }

    private func fade(from start: Float, to end: Float, step: TimeInterval) {
        guard let layer else { return }
        let spring = CrestMotion.collectionSpring
        layer.opacity = end
        let animation = BrowserStagePiece.motion("opacity", on: layer, lasting: spring.settlingDuration, step: step) {
            let progress = min(1, max(0, spring.value(target: Double(1), time: $0)))
            return NSNumber(value: start + (end - start) * Float(progress))
        }
        layer.add(animation, forKey: Self.fadeKey)
    }

    /// How far from where it lies the cell shows at `time`, and how fast it
    /// moves there, in points a second.
    private func shownGlide(at time: TimeInterval) -> (offset: CGSize, velocity: CGSize) {
        guard let glide = gliding, let elapsed = BrowserStagePiece.elapsed(Self.glideKey, on: layer, at: time),
            elapsed < glide.duration
        else { return (.zero, .zero) }
        let (spring, start, velocity) = (glide.spring, glide.offset, glide.velocity)
        return (
            CGSize(
                width: start.width
                    + spring.value(target: -start.width, initialVelocity: velocity.width, time: elapsed),
                height: start.height
                    + spring.value(target: -start.height, initialVelocity: velocity.height, time: elapsed)),
            CGSize(
                width: spring.velocity(target: -start.width, initialVelocity: velocity.width, time: elapsed),
                height: spring.velocity(target: -start.height, initialVelocity: velocity.height, time: elapsed))
        )
    }

    /// How much larger than its frame the plate shows at `time`.
    private func shownSize(at time: TimeInterval) -> CGSize {
        guard let size = sizing, let elapsed = BrowserStagePiece.elapsed(Self.sizeKey, on: plate.layer, at: time),
            elapsed < size.duration
        else { return .zero }
        let progress = size.spring.value(target: CGFloat(1), time: elapsed)
        return CGSize(width: size.offset.width * (1 - progress), height: size.offset.height * (1 - progress))
    }

    // MARK: - Mutators

    /// Sizes what the cell draws to the plate, or, while it holds its
    /// content, to the larger of the plate and the size it has, against the
    /// plate's top leading corner or in its middle.
    private func fitHost() {
        fitContent()
        let bounds = plate.bounds
        let edge = bounds.shrunk(by: plateInset)
        let washFrame = edge.insetBy(dx: -washOutset, dy: -washOutset)
        if wash.frame != washFrame {
            wash.frame = washFrame
            outline.path = outlinePath(in: washFrame.size)
        }
        let ringFrame = edge.offsetBy(dx: plate.frame.minX, dy: plate.frame.minY)
            .insetBy(dx: -ringReach, dy: -ringReach)
        if ring.frame != ringFrame { ring.frame = ringFrame }
    }

    /// The dashed outline just inside the plate's edge, where the plate's fill
    /// is `size` large.
    private func outlinePath(in size: CGSize) -> CGPath {
        let inset = washOutset + outline.lineWidth / 2
        let rect = CGRect(
            x: inset, y: inset, width: max(0, size.width - 2 * inset), height: max(0, size.height - 2 * inset))
        return RoundedRectangle(cornerRadius: max(0, plateRadius - outline.lineWidth / 2), style: .continuous)
            .path(in: rect).cgPath
    }

    private func fitContent() {
        guard let host else { return }
        let bounds = plate.bounds
        var size = bounds.size
        if holdsContent {
            // In the middle it needs no more room than it has, and elsewhere
            // it fills whatever the plate uncovers.
            size =
                centersContent && !host.frame.isEmpty
                ? host.frame.size
                : CGSize(width: max(bounds.width, host.frame.width), height: max(bounds.height, host.frame.height))
        }
        if let heldHeight { size.height = max(size.height, heldHeight) }
        let past = CGSize(width: bounds.width - size.width, height: bounds.height - size.height)
        let origin =
            centersContent
            ? CGPoint(x: past.width / 2, y: past.height / 2)
            : CGPoint(x: 0, y: plate.isFlipped ? 0 : past.height)
        let frame = CGRect(origin: origin, size: size)
        if host.frame != frame { host.frame = frame }
    }

    /// Ends every move where the cell lies.
    func settle() {
        settleGlide()
        settleSize()
    }

    private func settleGlide() {
        gliding = nil
        layer?.removeAnimation(forKey: Self.glideKey)
    }

    private func settleSize() {
        sizing = nil
        plate.layer?.removeAnimation(forKey: Self.sizeKey)
        wash.layer?.removeAnimation(forKey: Self.sizeKey)
        ring.layer?.removeAnimation(forKey: Self.sizeKey)
        outline.removeAnimation(forKey: Self.sizeKey)
        host?.layer?.removeAnimation(forKey: Self.centerKey)
    }
}
