import AppKit
import QuartzCore
import SwiftUI

/// A part of a stage that Core Animation moves, such as a card of the Space
/// manager or the command palette.
///
/// It lies at rest where its frame puts it, which is where its content is laid
/// out and takes presses. Its springs say how far from there it shows, how
/// much of it shows and how large it is drawn, and Core Animation plays them on
/// its layer at the display's full rate, so nothing inside it is laid out or
/// drawn again while it moves, and the app's own frame clock never paces it.
@MainActor
class BrowserStagePiece: NSView {
    // MARK: - Static Variables

    /// The keys of the piece's move and fade among its layer's animations.
    private static var motionKey: String { "motion" }
    private static var fadeKey: String { "fade" }

    // MARK: - Variables

    /// How far from its frame the piece shows, across and down.
    private var x = BrowserShellStageSpring(0)
    private var y = BrowserShellStageSpring(0)
    /// How much of the piece shows, from none to all of it.
    private var opacity = BrowserShellStageSpring(1, settlesWithin: 0.002)
    /// How large the piece is drawn, grown from the middle of its leading
    /// edge.
    private var scale = BrowserShellStageSpring(1, settlesWithin: 0.0005)
    /// Whether a spring changed since the piece last played them.
    private var needsPlay = true
    /// Whether the piece has been laid out, and so shows somewhere.
    private var hasLain = false
    /// Whether the piece keeps out of the pointer's and VoiceOver's way.
    var isAway = false
    /// Whether the piece's leading edge is its right one.
    var isRightToLeft = false

    override var isFlipped: Bool { true }

    /// When the piece's last spring settles, for a piece still on its way.
    var settlesAt: TimeInterval? {
        [x.settlesAt, y.settlesAt, opacity.settlesAt, scale.settlesAt].compactMap(\.self).max()
    }

    // MARK: - Initializers

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? {
        isAway ? nil : super.hitTest(point)
    }

    override func accessibilityChildren() -> [Any]? {
        isAway ? [] : super.accessibilityChildren()
    }

    // MARK: - Actions - Reading

    /// How far from its frame the piece shows at `time`.
    func offset(at time: TimeInterval) -> CGPoint {
        CGPoint(x: x.value(at: time), y: y.value(at: time))
    }

    /// How much of the piece shows at `time`.
    func shownOpacity(at time: TimeInterval) -> Double {
        min(1, max(0, opacity.value(at: time)))
    }

    // MARK: - Actions - Playing

    /// Plays the piece's springs on its layer from `time`, a sample each
    /// `step`, and rests the layer where they settle, if any changed since it
    /// last played them.
    func playIfNeeded(from time: TimeInterval, step: TimeInterval) {
        guard needsPlay, let layer else { return }
        needsPlay = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer.sublayerTransform = transform(at: .infinity)
        layer.opacity = Float(shownOpacity(at: .infinity))
        let moving = [x.settlesAt, y.settlesAt, scale.settlesAt].compactMap(\.self).max()
        if let end = moving, end > time {
            let motion = Self.keyframes(keyPath: "sublayerTransform", from: time, to: end, step: step, on: layer) {
                NSValue(caTransform3D: self.transform(at: $0))
            }
            layer.add(motion, forKey: Self.motionKey)
        } else {
            layer.removeAnimation(forKey: Self.motionKey)
        }
        if let end = opacity.settlesAt, end > time {
            let fade = Self.keyframes(keyPath: "opacity", from: time, to: end, step: step, on: layer) {
                NSNumber(value: Float(self.shownOpacity(at: $0)))
            }
            layer.add(fade, forKey: Self.fadeKey)
        } else {
            layer.removeAnimation(forKey: Self.fadeKey)
        }
    }

    /// The time between two frames on `screen`, the step a piece samples
    /// its springs at.
    static func frameStep(on screen: NSScreen?) -> TimeInterval {
        1 / Double(max(60, screen?.maximumFramesPerSecond ?? 60))
    }

    /// A keyframe animation of `keyPath` on `layer` from `time` until `end`,
    /// sampled each `step`, held at its first value until it starts, which
    /// the render server plays at the display's full rate.
    static func keyframes(
        keyPath: String, from time: TimeInterval, to end: TimeInterval, step: TimeInterval, on layer: CALayer,
        value: (TimeInterval) -> Any
    ) -> CAKeyframeAnimation {
        let steps = max(1, Int(((end - time) / step).rounded(.up)))
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = (0...steps).map { value(min(end, time + Double($0) * step)) }
        animation.duration = Double(steps) * step
        animation.beginTime = layer.convertTime(time, from: nil)
        animation.fillMode = .backwards
        let rate = Float(1 / step)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: rate / 2, maximum: rate, preferred: rate)
        return animation
    }

    /// A keyframe animation of `keyPath` on `layer` lasting `duration`,
    /// sampled each `step` with `value` at the time since it began. It
    /// begins with the frame that first shows it, so a main thread busy
    /// until that frame delays the motion rather than skipping its start,
    /// and motions started together begin together, as SwiftUI's own do.
    static func motion(
        _ keyPath: String, on layer: CALayer, lasting duration: TimeInterval, step: TimeInterval,
        value: (TimeInterval) -> Any
    ) -> CAKeyframeAnimation {
        let animation = keyframes(keyPath: keyPath, from: 0, to: duration, step: step, on: layer, value: value)
        animation.beginTime = 0
        return animation
    }

    /// How long the motion under `key` on `layer` has run at `time`: none
    /// while it waits for the frame that first shows it, and nil once it
    /// has ended.
    static func elapsed(_ key: String, on layer: CALayer?, at time: TimeInterval) -> TimeInterval? {
        guard let layer, let animation = layer.animation(forKey: key) else { return nil }
        guard animation.beginTime > 0 else { return 0 }
        return max(0, time - layer.convertTime(animation.beginTime, to: nil))
    }

    /// How the piece's layer carries its content at `time`: away from its
    /// frame, grown from the middle of its leading edge.
    private func transform(at time: TimeInterval) -> CATransform3D {
        let shown = offset(at: time)
        let size = scale.value(at: time)
        guard size != 1 else { return CATransform3DMakeTranslation(shown.x, shown.y, 0) }
        let pivot = CGPoint(x: isRightToLeft ? bounds.width : 0, y: bounds.height / 2)
        var transform = CATransform3DMakeTranslation(-pivot.x, -pivot.y, 0)
        transform = CATransform3DConcat(transform, CATransform3DMakeScale(size, size, 1))
        return CATransform3DConcat(transform, CATransform3DMakeTranslation(pivot.x + shown.x, pivot.y + shown.y, 0))
    }

    // MARK: - Mutators

    /// Lays the piece at rest at `frame`, where its content is laid out and
    /// takes presses, showing where it showed. A piece laid out for the first
    /// time shows at its frame.
    func lie(at frame: NSRect) {
        guard frame != self.frame || !hasLain else { return }
        if hasLain {
            x.shift(by: self.frame.minX - frame.minX)
            y.shift(by: self.frame.minY - frame.minY)
        }
        hasLain = true
        self.frame = frame
        needsPlay = true
    }

    /// Sends the piece to show `offset` from its frame along `spring` once
    /// `delay` has passed, or puts it there at once without one.
    func move(to offset: CGPoint, at time: TimeInterval, along spring: Spring?, after delay: TimeInterval = 0) {
        let before = (x.target, y.target, x.settlesAt, y.settlesAt)
        x.move(to: offset.x, at: time, along: spring, after: delay)
        y.move(to: offset.y, at: time, along: spring, after: delay)
        if before != (x.target, y.target, x.settlesAt, y.settlesAt) { needsPlay = true }
    }

    /// Fades the piece to `value` along `spring` once `delay` has passed.
    func fade(to value: Double, at time: TimeInterval, along spring: Spring?, after delay: TimeInterval = 0) {
        let before = (opacity.target, opacity.settlesAt)
        opacity.move(to: value, at: time, along: spring, after: delay)
        if before != (opacity.target, opacity.settlesAt) { needsPlay = true }
    }

    /// Grows or shrinks the piece to `value` along `spring` once `delay`
    /// has passed.
    func grow(to value: Double, at time: TimeInterval, along spring: Spring?, after delay: TimeInterval = 0) {
        let before = (scale.target, scale.settlesAt)
        scale.move(to: value, at: time, along: spring, after: delay)
        if before != (scale.target, scale.settlesAt) { needsPlay = true }
    }

    /// Ends the moves that have settled by `time`.
    func settle(at time: TimeInterval) {
        x.settle(at: time)
        y.settle(at: time)
        opacity.settle(at: time)
        scale.settle(at: time)
    }
}

/// A piece of a stage whose content SwiftUI draws in a hosting view of its
/// own, standing out past the piece by `outset` on every side so a shadow has
/// room, and taking presses only over the piece itself, or only over the part
/// of it its content says it stands in.
@MainActor
final class BrowserStageHostedPiece<Content: View>: BrowserStagePiece {
    // MARK: - Variables

    let host: BrowserShellStageRegionHostingView<Content>
    /// How far the hosting view stands out past the piece on every side.
    let outset: CGFloat
    /// Where in the piece its content stands and takes presses, or nil for
    /// all of the piece.
    var pressRegion: NSRect? {
        didSet { placeHitRegion() }
    }

    // MARK: - Initializers

    init(_ content: Content, outset: CGFloat = 0) {
        host = BrowserShellStageRegionHostingView(rootView: content)
        self.outset = outset
        super.init()
        // The piece sizes its hosting view; nothing in it measures itself or
        // keeps out of the window's safe area.
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Hits

    /// A piece with a press region lets a press anywhere else through to
    /// what lies under it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self && pressRegion != nil ? nil : hit
    }

    // MARK: - Actions - Layout

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let frame = bounds.insetBy(dx: -outset, dy: -outset)
        if host.frame != frame { host.frame = frame }
        placeHitRegion()
    }

    /// Lets the hosting view take presses over the press region, or over the
    /// whole piece.
    private func placeHitRegion() {
        host.hitRegion = (pressRegion ?? bounds).offsetBy(dx: outset, dy: outset)
    }
}
