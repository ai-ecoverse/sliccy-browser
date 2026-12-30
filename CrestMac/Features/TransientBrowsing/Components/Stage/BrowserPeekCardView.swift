import AppKit
import QuartzCore
import SwiftUI

/// A Peek's card and its controls, which SwiftUI lays out and draws at rest
/// in a hosting view of their own, and which Core Animation carries along
/// the card's spring, out of its link and back into it, at the display's
/// full rate.
///
/// The card lies where SwiftUI rests it, which is where it takes presses.
/// Its spring is the one ``BrowserTransientMotion`` poses, sampled across
/// the surface the stage's ground covers, so nothing in the card is laid
/// out or drawn again while it moves. It takes presses only over its
/// controls and its page, and lets the rest through to the ground.
@MainActor
final class BrowserPeekCardView<Content: View>: NSView {
    // MARK: - Types

    /// What the card's motion was last played from.
    private struct Staging: Equatable {
        let state: BrowserPeekMotionState?
        let reduceMotion: Bool
        let pace: BrowserPeekPace
        let containerSize: CGSize
        /// The card's frame on the surface it moves across.
        let frame: CGRect
    }

    /// The card and its controls as the hosting view shows them, in the
    /// environment of the view the card stands in: a hosting view of its
    /// own would start them over from the window's.
    private struct Root: View {
        let content: Content
        let environment: EnvironmentValues
        let reportPart: @MainActor (BrowserTransientStagePart, CGRect) -> Void

        var body: some View {
            content
                // Keep the stage at the offered size. Otherwise measuring the
                // host applies Peek size once and laying it out applies it again,
                // leaving the centered card's hit regions offset from its views.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .coordinateSpace(.named(BrowserTransientStagePart.spaceName))
                .environment(\.browserTransientStagePart, reportPart)
                .padding(BrowserPeekCardView.shadowOutset)
                .environment(\.self, environment)
        }
    }

    // MARK: - Static Variables

    /// How far the hosting view stands out past the card on every side, so
    /// the card's shadow has room.
    private static var shadowOutset: CGFloat { 48 }
    /// The keys of the card's move and fade among its layers' animations.
    private static var motionKey: String { "motion" }
    private static var fadeKey: String { "fade" }

    // MARK: - Variables

    /// The stage whose ground the card moves across.
    weak var stage: BrowserPeekStage?
    private let host: NSHostingController<Root>
    /// The card's motion, as the surface last gave it.
    private var motion: BrowserTransientStageMotion?
    /// Where in the card each part of it that takes presses stands.
    private var parts: [BrowserTransientStagePart: CGRect] = [:]
    /// What the card's motion was last played from.
    private var staging: Staging?

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    init(content: Content, environment: EnvironmentValues) {
        host = NSHostingController(
            rootView: Root(content: content, environment: environment, reportPart: { _, _ in }))
        super.init(frame: .zero)
        wantsLayer = true
        // The card sizes its hosting view; nothing in it measures itself or
        // keeps out of the window's safe area.
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.view.wantsLayer = true
        addSubview(host.view)
        // Nothing shows until the card's motion first plays, so the card
        // never flashes at rest before it grows.
        host.view.layer?.opacity = 0
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Reading

    /// The card's size for `proposal`, as SwiftUI lays it out.
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let outset = Self.shadowOutset * 2
        let size = host.sizeThatFits(
            in: CGSize(
                width: proposal.width.map { $0 + outset } ?? .infinity,
                height: proposal.height.map { $0 + outset } ?? .infinity))
        return CGSize(width: max(0, size.width - outset), height: max(0, size.height - outset))
    }

    // MARK: - Actions - Hits

    /// A press beside the card's parts lands on the ground under the card:
    /// the view SwiftUI keeps the card in would take it otherwise.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard !parts.isEmpty, !parts.values.contains(where: { $0.contains(local) }) else {
            return super.hitTest(point)
        }
        guard let ground = stage?.ground, let below = ground.superview else { return nil }
        return ground.hitTest(below.convert(point, from: superview))
    }

    // MARK: - Actions - Layout

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let frame = bounds.insetBy(dx: -Self.shadowOutset, dy: -Self.shadowOutset)
        if host.view.frame != frame { host.view.frame = frame }
        play()
    }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        play()
    }

    // MARK: - Actions - Playing

    /// Plays the card's motion from now on its layers, if it or where the
    /// card stands changed since it last played: the card's layer carries
    /// its content along the spring, and its hosting view's layer fades it.
    func play() {
        guard let motion, let ground = stage?.ground, !bounds.isEmpty, let layer,
            let fadeLayer = host.view.layer
        else { return }
        let middle = convert(NSPoint(x: bounds.midX, y: bounds.midY), to: ground)
        let frame = CGRect(
            x: middle.x - bounds.width / 2, y: middle.y - bounds.height / 2, width: bounds.width,
            height: bounds.height)
        let next = Staging(
            state: motion.state, reduceMotion: motion.reduceMotion, pace: motion.pace,
            containerSize: motion.containerSize, frame: frame)
        guard next != staging else { return }
        staging = next
        let now = Date()
        let time = CACurrentMediaTime()
        func pose(at date: Date) -> BrowserTransientMotion.Pose {
            BrowserTransientMotion.pose(
                for: motion.state, frame: frame, containerSize: motion.containerSize, at: date,
                reduceMotion: motion.reduceMotion, pace: motion.pace)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        // A held card stands where it is held; a released one rests where its
        // spring ends.
        let rest = pose(at: .distantFuture)
        layer.sublayerTransform = transform(for: rest, frame: frame, in: layer)
        fadeLayer.opacity = Float(rest.opacity)
        guard
            let releasedAt = motion.state?.releasedAt,
            BrowserTransientMotion.isSettling(
                motion.state, at: now, reduceMotion: motion.reduceMotion, pace: motion.pace)
        else {
            layer.removeAnimation(forKey: Self.motionKey)
            fadeLayer.removeAnimation(forKey: Self.fadeKey)
            return
        }
        let end = time + BrowserTransientMotion.settledAt(releasedAt, pace: motion.pace).timeIntervalSince(now)
        let step = BrowserStagePiece.frameStep(on: window?.screen)
        let move = BrowserStagePiece.keyframes(
            keyPath: "sublayerTransform", from: time, to: end, step: step, on: layer
        ) {
            NSValue(
                caTransform3D: self.transform(for: pose(at: now.addingTimeInterval($0 - time)), frame: frame, in: layer)
            )
        }
        layer.add(move, forKey: Self.motionKey)
        // Only a card going back into its link fades as it moves.
        guard motion.state?.returnsToSource == true else {
            fadeLayer.removeAnimation(forKey: Self.fadeKey)
            return
        }
        let fade = BrowserStagePiece.keyframes(keyPath: "opacity", from: time, to: end, step: step, on: fadeLayer) {
            NSNumber(value: Float(pose(at: now.addingTimeInterval($0 - time)).opacity))
        }
        fadeLayer.add(fade, forKey: Self.fadeKey)
    }

    /// How the card's layer carries its content in `pose`: the card's middle
    /// moved to the pose's, and the card grown about its middle.
    private func transform(
        for pose: BrowserTransientMotion.Pose, frame: CGRect, in layer: CALayer
    ) -> CATransform3D {
        // The layer applies its transform about its anchor point.
        let anchor = CGPoint(
            x: layer.bounds.minX + layer.anchorPoint.x * layer.bounds.width,
            y: layer.bounds.minY + layer.anchorPoint.y * layer.bounds.height)
        let middle = convertToLayer(NSPoint(x: bounds.midX, y: bounds.midY))
        let shown = convertToLayer(
            NSPoint(x: bounds.midX + pose.center.x - frame.midX, y: bounds.midY + pose.center.y - frame.midY))
        var transform = CATransform3DMakeTranslation(anchor.x - middle.x, anchor.y - middle.y, 0)
        transform = CATransform3DConcat(transform, CATransform3DMakeScale(pose.scale, pose.scale, 1))
        return CATransform3DConcat(transform, CATransform3DMakeTranslation(shown.x - anchor.x, shown.y - anchor.y, 0))
    }

    // MARK: - Mutators

    /// Shows `content` as the card and its controls in `environment`, and
    /// plays `motion` if it changed.
    func show(_ content: Content, in environment: EnvironmentValues, moving motion: BrowserTransientStageMotion) {
        host.rootView = Root(content: content, environment: environment) { [weak self] part, frame in
            self?.parts[part] = frame
        }
        self.motion = motion
        play()
    }
}
