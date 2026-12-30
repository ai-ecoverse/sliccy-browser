import AppKit
import QuartzCore
import SwiftUI

/// The tab's own icon and the peeked site's on the Mac, which Core Animation
/// carries past each other in step with the Peek's card. Opening a Peek keeps
/// the app busy making its page, and the icons keep moving meanwhile, as the
/// card does.
struct BrowserPlatformTabPeekStage<Own: View, Card: View>: NSViewRepresentable {
    // MARK: - Variables

    let look: BrowserTabPeekLook
    let size: CGFloat
    let reduceMotion: Bool
    let own: Own
    let card: Card

    // MARK: - Actions - Representing

    func makeNSView(context: Context) -> BrowserTabPeekStageView<Own, Card> {
        BrowserTabPeekStageView(own: own, card: card, environment: context.environment)
    }

    func updateNSView(_ view: BrowserTabPeekStageView<Own, Card>, context: Context) {
        view.show(own: own, card: card, in: context.environment)
        view.play(look, size: size, reduceMotion: reduceMotion)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView: BrowserTabPeekStageView<Own, Card>, context: Context
    ) -> CGSize? {
        CGSize(width: size, height: size)
    }
}

/// Holds the two icons, each in a hosting view of its own, and plays their
/// poses on their layers.
@MainActor
final class BrowserTabPeekStageView<Own: View, Card: View>: NSView {
    // MARK: - Types

    /// An icon as its hosting view shows it, in the environment of the row or
    /// tile it stands in, with room around it for its shadow.
    private struct Root<Icon: View>: View {
        let icon: Icon
        let environment: EnvironmentValues

        var body: some View {
            icon
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(BrowserTabPeekStageView.outset)
                .environment(\.self, environment)
        }
    }

    /// Where an icon stands, measured down from the top as SwiftUI does.
    private final class Place: NSView {
        override var isFlipped: Bool { true }
    }

    /// What the icons were last played from.
    private struct Staging: Equatable {
        let startedAt: Date
        let arrangement: BrowserTabPeekArrangement
        let size: CGFloat
        let reduceMotion: Bool
        let pace: BrowserPeekPace
    }

    // MARK: - Static Variables

    /// How far each hosting view stands out past its icon.
    private static var outset: CGFloat { 8 }
    /// How late icons new to the screen may set off and still play their whole
    /// way.
    private static var grace: TimeInterval { 0.25 }

    // MARK: - Variables

    private let ownPlace = Place()
    private let cardPlace = Place()
    private let ownHost: NSHostingView<Root<Own>>
    private let cardHost: NSHostingView<Root<Card>>
    private var staging: Staging?

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    init(own: Own, card: Card, environment: EnvironmentValues) {
        ownHost = NSHostingView(rootView: Root(icon: own, environment: environment))
        cardHost = NSHostingView(rootView: Root(icon: card, environment: environment))
        super.init(frame: .zero)
        wantsLayer = true
        for (place, host) in [(ownPlace, ownHost as NSView), (cardPlace, cardHost)] {
            place.wantsLayer = true
            host.wantsLayer = true
            place.addSubview(host)
            addSubview(place)
        }
        ownHost.sizingOptions = []
        cardHost.sizingOptions = []
        ownHost.safeAreaRegions = []
        cardHost.safeAreaRegions = []
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Hits

    /// The row, the tile and the button over the icons take the presses.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        for place in [ownPlace, cardPlace] {
            place.frame = bounds
            place.subviews.first?.frame = bounds.insetBy(dx: -Self.outset, dy: -Self.outset)
        }
    }

    // MARK: - Actions - Playing

    /// Plays both icons along `look`'s spring from now on, if it changed since
    /// they last played it.
    func play(_ look: BrowserTabPeekLook, size: CGFloat, reduceMotion: Bool) {
        let pace = BrowserPeekPace.tabIcon
        let next = Staging(
            startedAt: look.peek.startedAt, arrangement: look.arrangement, size: size, reduceMotion: reduceMotion,
            pace: pace)
        guard next != staging else { return }
        // The frame that sets the icons off comes a moment after the Peek
        // does, once the row is drawn again. They start from the beginning
        // then, so the peeked site's icon is seen to come out from behind.
        // Icons already standing here play a new move whole, however long the
        // app was busy before it drew them again, as it is while it keeps a
        // Peek's page.
        let setsOff = staging.map { $0.startedAt != next.startedAt } ?? false
        let late = Date().timeIntervalSince(look.peek.startedAt)
        let now = setsOff || late < Self.grace ? look.peek.startedAt : Date()
        staging = next
        let start = CACurrentMediaTime()
        let end = start + look.peek.settlesAt(pace).timeIntervalSince(now)
        func moment(_ time: TimeInterval) -> BrowserTabPeekMoment {
            let date = time.isFinite ? now.addingTimeInterval(time - start) : .distantFuture
            return look.moment(at: date, pace: pace, reduceMotion: reduceMotion)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let step = BrowserStagePiece.frameStep(on: window?.screen)
        func set(_ layer: CALayer?, _ keyPath: String, discrete: Bool = false, value: (TimeInterval) -> Any) {
            guard let layer else { return }
            layer.setValue(value(.infinity), forKeyPath: keyPath)
            guard end > start, !pace.snaps else { return layer.removeAnimation(forKey: keyPath) }
            let motion = BrowserStagePiece.keyframes(
                keyPath: keyPath, from: start, to: end, step: step, on: layer, value: value)
            if discrete { motion.calculationMode = .discrete }
            layer.add(motion, forKey: keyPath)
        }
        set(ownPlace.layer, "sublayerTransform") { self.transform(moment($0).own, size: size) }
        set(ownHost.layer, "opacity") { NSNumber(value: moment($0).own.opacity) }
        set(cardPlace.layer, "sublayerTransform") { self.transform(moment($0).card, size: size) }
        set(cardHost.layer, "opacity") { NSNumber(value: moment($0).card.opacity) }
        set(cardPlace.layer, "zPosition", discrete: true) { NSNumber(value: moment($0).isCardInFront ? 1.0 : -1.0) }
    }

    /// How a layer of `size` carries an icon in `pose`, about its middle.
    private func transform(_ pose: BrowserTabPeekArrangement.Pose, size: CGFloat) -> NSValue {
        // The layer applies its transform about its anchor point, which
        // AppKit keeps in a corner; the icon turns about its own middle.
        let anchor = ownPlace.layer?.anchorPoint ?? .zero
        let middle = CGPoint(x: (0.5 - anchor.x) * size, y: (0.5 - anchor.y) * size)
        var transform = CATransform3DMakeTranslation(-middle.x, -middle.y, 0)
        transform = CATransform3DConcat(transform, CATransform3DMakeScale(pose.scale, pose.scale, 1))
        transform = CATransform3DConcat(transform, CATransform3DMakeRotation(pose.angle * .pi / 180, 0, 0, 1))
        return NSValue(
            caTransform3D: CATransform3DConcat(
                transform,
                CATransform3DMakeTranslation(
                    middle.x + pose.offset.width * size, middle.y + pose.offset.height * size, 0)))
    }

    // MARK: - Mutators

    /// Shows `own` and `card` in `environment`.
    func show(own: Own, card: Card, in environment: EnvironmentValues) {
        ownHost.rootView = Root(icon: own, environment: environment)
        cardHost.rootView = Root(icon: card, environment: environment)
    }
}
