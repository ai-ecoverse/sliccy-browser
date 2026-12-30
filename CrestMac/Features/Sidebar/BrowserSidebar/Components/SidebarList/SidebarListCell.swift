import AppKit
import SwiftUI

/// One cell of the native sidebar list: a SwiftUI view of `Content` in a
/// hosting view of its own, which the list lays out, reuses for another row
/// once this one leaves the screen, and moves on Core Animation.
///
/// The hosting view sits inside a plain view so the list animates a layer
/// SwiftUI never touches.
///
/// A row's hosting view stands taller than any row and keeps its size, and
/// the cell shows it only down to the cell's foot. A row that opens or
/// closes changes the cell's height alone, which the cell glides on the
/// render server, and SwiftUI never lays the row out again for it nor
/// shows the row where it lay in a hosting view of another size.
@MainActor
final class SidebarListCell<Content: View>: NSView {
    // MARK: - Types

    /// What shows of a row: the cell, and past its top and sides as far as
    /// a selected row's glow reaches.
    private final class RowClip: NSView {
        override var isFlipped: Bool { true }
    }

    /// A row's hosting view, which follows the pointer only while its list
    /// does: a picture of the list neither hovers nor shows tooltips.
    ///
    /// AppKit removes a tooltip by the tag it gave it, so a picture's
    /// tooltips still get one, over nothing.
    private final class RowHost: NSHostingView<Content> {
        var tracksPointer = true {
            didSet {
                guard !tracksPointer else { return }
                for area in trackingAreas where area.owner as? NSView === self { removeTrackingArea(area) }
            }
        }

        override func addTrackingArea(_ trackingArea: NSTrackingArea) {
            guard tracksPointer else { return }
            super.addTrackingArea(trackingArea)
        }

        override func addToolTip(_ rect: NSRect, owner: Any, userData data: UnsafeMutableRawPointer?) -> ToolTipTag {
            super.addToolTip(tracksPointer ? rect : .zero, owner: owner, userData: data)
        }

        override func addTrackingRect(
            _ rect: NSRect, owner: Any, userData data: UnsafeMutableRawPointer?, assumeInside flag: Bool
        ) -> TrackingRectTag {
            super.addTrackingRect(
                tracksPointer ? rect : .zero, owner: owner, userData: data, assumeInside: tracksPointer && flag)
        }
    }

    // MARK: - Static Variables

    private static var glideKey: String { "sidebar-list-glide" }
    private static var fadeKey: String { "sidebar-list-fade" }
    private static var clipKey: String { "sidebar-list-clip" }
    /// How far past the cell a row may draw.
    private static var rowOutset: CGFloat { BrowserTabSelectionGlow.outset }
    /// How tall a row's hosting view stands, taller than nearly any row.
    private static var rowHostHeight: CGFloat { 2000 }

    // MARK: - Variables

    /// The entry the cell draws, or nil while it waits in the pool.
    private(set) var entryID: SidebarListEntry.ID?
    /// The kind of row the cell draws, or last drew.
    var reuseKind = SidebarListEntry.ReuseKind.other
    /// What the cell hosts, made once it first draws.
    private var host: RowHost?
    /// Whether what the cell draws follows the pointer: its hover, and the
    /// tooltips SwiftUI shows over it.
    var tracksPointer = true {
        didSet { host?.tracksPointer = tracksPointer }
    }
    /// What shows of the row the cell draws, or nil for a cell that draws
    /// a surface filling it.
    private let rowClip: RowClip?
    /// The glide under way: how far from where the cell lies it began, how
    /// fast it moved then, how long it lasts, and along what.
    private var gliding: (offset: CGSize, velocity: CGSize, duration: TimeInterval, spring: Spring)?
    /// The fade under way: from what opacity to what, and along what.
    private var fading: (from: Float, to: Float, spring: Spring)?
    /// The foot under way: how far below the cell's top it began and comes
    /// to, and along what.
    private var footing: (from: CGFloat, to: CGFloat, spring: Spring)?

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    /// A cell for a list row when `drawsRow`, and otherwise for a surface
    /// that fills the cell.
    init(drawsRow: Bool = false) {
        rowClip = drawsRow ? RowClip() : nil
        super.init(frame: .zero)
        wantsLayer = true
        guard let rowClip else { return }
        rowClip.wantsLayer = true
        rowClip.clipsToBounds = true
        addSubview(rowClip)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        guard let rowClip else { return super.resizeSubviews(withOldSize: oldSize) }
        let outset = Self.rowOutset
        rowClip.frame = bounds.insetBy(dx: -outset, dy: -outset)
        guard let host else { return }
        // Grown only for a row taller than it, and never shrunk.
        let height = host.frame.height >= bounds.height ? host.frame.height : bounds.height * 2
        host.frame = CGRect(x: outset, y: outset, width: bounds.width, height: height)
    }

    // MARK: - Actions - Input

    /// A departing row still draws at its old position. The next row already
    /// owns that space, including a second click on the close button.
    override func hitTest(_ point: NSPoint) -> NSView? {
        fading?.to == 0 ? nil : super.hitTest(point)
    }

    // MARK: - Actions - Drawing

    /// Draws `view` for `id`. A cell the list hands from one row to another
    /// of the same kind keeps its SwiftUI views and only updates them.
    func show(_ view: Content, for id: SidebarListEntry.ID? = nil) {
        entryID = id
        if let host {
            host.rootView = view
            return
        }
        let host = RowHost(rootView: view)
        host.tracksPointer = tracksPointer
        host.sizingOptions = []
        // A row ignores the window's safe area. Following it, each row would
        // update itself on every frame the list scrolls.
        host.safeAreaRegions = []
        self.host = host
        guard let rowClip else {
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            addSubview(host)
            return
        }
        host.frame.size.height = Self.rowHostHeight
        rowClip.addSubview(host)
        resizeSubviews(withOldSize: bounds.size)
    }

    /// Puts the cell away for the pool, still drawing its last row so the
    /// next row of its kind only updates it. Unless it `hides`, it shows on
    /// until the list, in the same update, hands it to that row or hides it.
    func stow(hides: Bool) {
        entryID = nil
        settle()
        layer?.opacity = 1
        if hides { isHidden = true }
    }

    // MARK: - Actions - Moving

    /// How far from where it lies the cell shows at `time`, in the list's
    /// coordinates.
    func shownOffset(at time: TimeInterval) -> CGSize { shownGlide(at: time).offset }

    /// How far from where it lies the cell shows at `time`, and how fast it
    /// moves there, in points a second.
    private func shownGlide(at time: TimeInterval) -> (offset: CGSize, velocity: CGSize) {
        guard let glide = gliding, let elapsed = BrowserStagePiece.elapsed(Self.glideKey, on: layer, at: time),
            elapsed < glide.duration
        else { return (.zero, .zero) }
        let spring = glide.spring
        let (start, velocity) = (glide.offset, glide.velocity)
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

    /// Shows the cell `offset` from where it lies, past any glide still
    /// under way, and glides it home along `spring`, sampled each `step`,
    /// keeping the speed of the glide it takes over, so a row the drag turns
    /// mid-glide carries on rather than starting again from rest.
    /// `direction` is which way the layer's y runs against the list's.
    func glide(from offset: CGSize, along spring: Spring, step: TimeInterval, direction: CGFloat) {
        guard let layer else { return }
        let shown = shownGlide(at: CACurrentMediaTime())
        let start = CGSize(width: offset.width + shown.offset.width, height: offset.height + shown.offset.height)
        let velocity = shown.velocity
        guard abs(start.width) > 0.25 || abs(start.height) > 0.25 else { return settleGlide() }
        let duration = max(
            spring.settlingDuration,
            spring.settlingDuration(target: -start.width, initialVelocity: velocity.width, epsilon: 0.1),
            spring.settlingDuration(target: -start.height, initialVelocity: velocity.height, epsilon: 0.1))
        gliding = (start, velocity, duration, spring)
        let animation = BrowserStagePiece.motion("position", on: layer, lasting: duration, step: step) {
            let x = start.width + spring.value(target: -start.width, initialVelocity: velocity.width, time: $0)
            let y = start.height + spring.value(target: -start.height, initialVelocity: velocity.height, time: $0)
            return NSValue(point: CGPoint(x: x, y: y * direction))
        }
        animation.isAdditive = true
        layer.add(animation, forKey: Self.glideKey)
    }

    /// Fades the cell to `end` opacity along `spring`, from where any fade
    /// under way shows it, or from `start`.
    func fade(from start: Float, to end: Float, along spring: Spring, step: TimeInterval) {
        guard let layer else { return }
        let elapsed = BrowserStagePiece.elapsed(Self.fadeKey, on: layer, at: CACurrentMediaTime())
        let shown =
            fading.map { fade in
                guard let elapsed else { return fade.to }
                let progress = min(1, max(0, fade.spring.value(target: Double(1), time: elapsed)))
                return fade.from + (fade.to - fade.from) * Float(progress)
            } ?? start
        fading = (shown, end, spring)
        layer.opacity = end
        let animation = BrowserStagePiece.motion("opacity", on: layer, lasting: spring.settlingDuration, step: step) {
            let progress = min(1, max(0, spring.value(target: Double(1), time: $0)))
            return NSNumber(value: shown + (end - shown) * Float(progress))
        }
        layer.add(animation, forKey: Self.fadeKey)
    }

    /// Ends the glide where the cell lies.
    func settleGlide() {
        gliding = nil
        layer?.removeAnimation(forKey: Self.glideKey)
    }

    /// How tall the cell shows at `time`: down to its foot while that moves,
    /// and otherwise its height.
    func shownHeight(at time: TimeInterval) -> CGFloat {
        guard let foot = footing, let elapsed = BrowserStagePiece.elapsed(Self.clipKey, on: rowClip?.layer, at: time),
            elapsed < foot.spring.settlingDuration
        else { return bounds.height }
        return max(0, foot.from + (foot.to - foot.from) * foot.spring.value(target: CGFloat(1), time: elapsed))
    }

    /// Shows the cell, about to take `height`, as tall as it shows now and
    /// moves its foot to `height` along `spring`, so it meets the rows
    /// below, which glide along the same spring from the same frame.
    /// SwiftUI draws what the row opens or closes as the main thread finds
    /// time, and the cell shows none of it past where those rows have come
    /// to. A change already coming to `height` keeps on, in step with them.
    func resize(to height: CGFloat, along spring: Spring, step: TimeInterval) {
        guard rowClip != nil, abs(bounds.height - height) > 0.5 else { return }
        moveFoot(from: shownHeight(at: CACurrentMediaTime()), to: height, height: height, along: spring, step: step)
    }

    /// Shows the cell, `height` tall, only down to a foot `from` below its
    /// top, and moves the foot to `to` along `spring`, never above its top:
    /// where the top of the row below lies as it glides past a row that
    /// comes or goes. Not even the room for a glow a row at rest shows below
    /// its foot shows until the foot comes to rest.
    func moveFoot(from: CGFloat, to: CGFloat, height: CGFloat, along spring: Spring, step: TimeInterval) {
        guard let layer = rowClip?.layer else { return }
        guard abs(from - to) > 0.5 else { return settleResize() }
        footing = (from, to, spring)
        let outset = Self.rowOutset
        let animation = BrowserStagePiece.motion(
            "bounds.size.height", on: layer, lasting: spring.settlingDuration, step: step
        ) {
            let foot = max(0, from + (to - from) * spring.value(target: CGFloat(1), time: $0))
            return NSNumber(value: Double(foot - height - outset))
        }
        animation.isAdditive = true
        layer.add(animation, forKey: Self.clipKey)
    }

    /// Ends the change of height at the cell's own.
    func settleResize() {
        footing = nil
        rowClip?.layer?.removeAnimation(forKey: Self.clipKey)
    }

    /// Ends every motion where the cell lies.
    func settle() {
        settleGlide()
        settleResize()
        fading = nil
        layer?.removeAnimation(forKey: Self.fadeKey)
    }
}
