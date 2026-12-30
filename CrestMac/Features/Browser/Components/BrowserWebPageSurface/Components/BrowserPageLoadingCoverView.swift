import AppKit
import QuartzCore

/// The initial page backdrop, its one shimmer pass, and the real progress
/// hairline. Core Animation interpolates presentation between engine updates.
/// A list that waits for its rows wears the same cover, its shimmer passing
/// down the list until they arrive.
final class BrowserPageLoadingCoverView: NSView {
    // MARK: - Static Variables

    private static let progressHeight: CGFloat = 2
    private static let textureWidth = 256
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    // MARK: - Types

    enum Phase {
        case idle
        case waiting
        case painted
    }

    struct Appearance: Equatable {
        let canvas: CGColor
        let shimmer: CGColor
        let accent: CGColor
        let reduceMotion: Bool
        let reduceTransparency: Bool

        var allowsDissolve: Bool { !reduceMotion && !reduceTransparency }
        /// Whether the backdrop hides what lies under the cover, as a page's
        /// does; a list's lets its Space's colours show through.
        var isOpaque: Bool { canvas.alpha >= 1 }
    }

    /// The way the shimmer passes over the cover, how often, and how soon.
    struct Sweep: Equatable {
        /// A page's: one pass across while it opens, once the load runs long
        /// enough to notice.
        static let across = Sweep(
            isVertical: false, repeats: false, cueDelay: CrestMotion.loadingCueDelay, startingPhase: 0)
        /// A list's: down the list, again and again until its rows arrive,
        /// from the moment it is covered, with the shimmer already at its top
        /// edge; the list waits out the delay itself before it asks for the
        /// cover.
        static let down = Sweep(isVertical: true, repeats: true, cueDelay: .zero, startingPhase: 0.3)

        let isVertical: Bool
        let repeats: Bool
        /// How long the cover waits before its shimmer and progress show.
        let cueDelay: Duration
        /// How far into its first pass the shimmer starts, as a share of the
        /// pass: at its start, out of sight, or partway, as it comes in.
        let startingPhase: Double

        /// The key path the pass moves the shimmer along.
        var translationKeyPath: String { isVertical ? "transform.translation.y" : "transform.translation.x" }

        /// The shimmer strip in track units: twice as long as the pane along
        /// the pass, as wide as it across.
        var stripBounds: CGRect {
            CGRect(x: 0, y: 0, width: isVertical ? 1 : 2, height: isVertical ? 2 : 1)
        }

        /// The strip moved `offset` track units along the pass.
        func translation(_ offset: CGFloat) -> CATransform3D {
            CATransform3DMakeTranslation(isVertical ? 0 : offset, isVertical ? offset : 0, 0)
        }
    }

    // MARK: - Variables

    private let clipLayer = CALayer()
    private let canvasLayer = CALayer()
    private let shimmerTrack = CALayer()
    private let shimmerLayer = CALayer()
    private let progressLayer = CALayer()
    private let sweep: Sweep
    private var cueTask: Task<Void, Never>?
    private var loadID: UUID?
    private var generation = 0
    private var phase = Phase.idle
    private var coverAppearance: Appearance?
    private var progress: CGFloat = 0
    private var showsProgress = false
    private var loadingAccessibilityLabel: String?

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    init(sweep: Sweep = .across) {
        self.sweep = sweep
        super.init(frame: .zero)
        layer = clipLayer
        wantsLayer = true
        clipLayer.masksToBounds = true
        clipLayer.addSublayer(canvasLayer)
        clipLayer.addSublayer(progressLayer)
        canvasLayer.allowsGroupOpacity = true
        canvasLayer.isOpaque = true
        canvasLayer.addSublayer(shimmerTrack)
        shimmerTrack.addSublayer(shimmerLayer)
        // The track maps one unit to the pane's width and height. The pass
        // stays the same fraction of the pane even when it resizes.
        shimmerTrack.anchorPoint = .zero
        shimmerTrack.bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
        shimmerLayer.anchorPoint = .zero
        shimmerLayer.bounds = sweep.stripBounds
        shimmerLayer.contentsGravity = .resize
        shimmerLayer.isOpaque = true
        progressLayer.anchorPoint = .zero
        canvasLayer.opacity = 0
        progressLayer.opacity = 0
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Presentation

    /// Shows `phase` of the load `loadID` names: a page, or a list's rows.
    func present(_ phase: Phase, loadID: UUID, appearance: Appearance, progress: CGFloat) {
        guard
            self.loadID != loadID || self.phase != phase || coverAppearance != appearance
                || self.progress != progress
        else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if self.loadID != loadID {
            reset()
            self.loadID = loadID
        }
        updateAppearance(appearance)
        let progressChanged = self.progress != progress
        self.progress = progress

        if self.phase != phase {
            cancelCue()
            self.phase = phase
            switch phase {
            case .idle: hideCover()
            case .waiting: waitForPaint()
            case .painted: revealPage()
            }
        }
        if phase == .waiting, showsProgress, progressChanged {
            updateProgress(animated: !appearance.reduceMotion)
        }
    }

    func setLoadingAccessibilityLabel(_ label: String?) {
        guard loadingAccessibilityLabel != label else { return }
        loadingAccessibilityLabel = label
        setAccessibilityLabel(label)
        setAccessibilityElement(label != nil)
    }

    func reset() {
        cancelCue()
        phase = .idle
        loadID = nil
        hideCover()
    }

    private func cancelCue() {
        generation &+= 1
        cueTask?.cancel()
        cueTask = nil
    }

    private func waitForPaint() {
        hideCover()
        canvasLayer.opacity = 1
        guard sweep.cueDelay > .zero else { return showCue() }
        let generation = generation
        let cueDelay = sweep.cueDelay
        cueTask = Task { [weak self] in
            try? await Task.sleep(for: cueDelay)
            guard !Task.isCancelled, let self, self.generation == generation else { return }
            self.showCue()
        }
    }

    private func showCue() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        cueTask = nil
        showsProgress = true
        updateProgress(animated: false)
        progressLayer.opacity = 1
        guard let appearance = coverAppearance, appearance.allowsDissolve,
            let texture = Self.makeShimmerTexture(appearance: appearance, sweep: sweep)
        else { return }

        shimmerLayer.contents = texture
        shimmerLayer.opacity = 1
        shimmerLayer.transform = sweep.translation(1)
        let pass = CABasicAnimation(keyPath: sweep.translationKeyPath)
        pass.fromValue = -2
        pass.toValue = 1
        pass.duration = CrestMotion.loadingShimmerTransition
        pass.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pass.timeOffset = CrestMotion.loadingShimmerTransition * sweep.startingPhase
        if sweep.repeats { pass.repeatCount = .infinity }
        shimmerLayer.add(pass, forKey: "shimmer")
    }

    private func revealPage() {
        guard showsProgress, coverAppearance?.allowsDissolve == true else {
            hideCover()
            return
        }
        showsProgress = false
        // Freeze the pass where the ready frame caught it. Fade only the
        // cover, with the engine already showing at full opacity behind it.
        shimmerLayer.transform = shimmerLayer.presentation()?.transform ?? shimmerLayer.transform
        shimmerLayer.removeAllAnimations()
        dissolve(canvasLayer)
        dissolve(progressLayer)
    }

    private func dissolve(_ layer: CALayer) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.opacity
        fade.toValue = 0
        fade.duration = CrestMotion.contentRevealTransition
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.opacity = 0
        layer.add(fade, forKey: "reveal")
    }

    private func hideCover() {
        showsProgress = false
        canvasLayer.removeAllAnimations()
        canvasLayer.opacity = 0
        progressLayer.removeAllAnimations()
        progressLayer.opacity = 0
        shimmerLayer.removeAllAnimations()
        shimmerLayer.opacity = 0
    }

    private func updateAppearance(_ appearance: Appearance) {
        guard coverAppearance != appearance else { return }
        let previous = coverAppearance
        coverAppearance = appearance
        canvasLayer.backgroundColor = appearance.canvas
        canvasLayer.isOpaque = appearance.isOpaque
        shimmerLayer.isOpaque = appearance.isOpaque
        progressLayer.backgroundColor = appearance.accent
        if appearance.reduceMotion { progressLayer.removeAnimation(forKey: "progress") }

        if !appearance.allowsDissolve {
            shimmerLayer.removeAllAnimations()
            shimmerLayer.opacity = 0
            canvasLayer.removeAnimation(forKey: "reveal")
            progressLayer.removeAnimation(forKey: "reveal")
        } else if shimmerLayer.opacity != 0,
            shimmerLayer.animation(forKey: "shimmer") != nil || canvasLayer.animation(forKey: "reveal") != nil,
            previous?.canvas != appearance.canvas || previous?.shimmer != appearance.shimmer
        {
            shimmerLayer.contents = Self.makeShimmerTexture(appearance: appearance, sweep: sweep)
        }
    }

    private func updateProgress(animated: Bool) {
        let previous = progressLayer.presentation()?.transform ?? progressLayer.transform
        let next = CATransform3DMakeScale(progress, 1, 1)
        progressLayer.transform = next
        guard animated else { return }
        let change = CABasicAnimation(keyPath: "transform")
        change.fromValue = NSValue(caTransform3D: previous)
        change.toValue = NSValue(caTransform3D: next)
        change.duration = CrestMotion.loadingProgressTransition
        change.timingFunction = CAMediaTimingFunction(name: .easeOut)
        progressLayer.add(change, forKey: "progress")
    }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        guard canvasLayer.frame != bounds else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvasLayer.frame = bounds
        shimmerTrack.transform = CATransform3DMakeScale(bounds.width, bounds.height, 1)
        progressLayer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: Self.progressHeight)
        CATransaction.commit()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private static func makeShimmerTexture(appearance: Appearance, sweep: Sweep) -> CGImage? {
        let color = appearance.shimmer
        let stops: [CGFloat] = [0, 0.10, 0.50, 0.88, 1, 0.88, 0.50, 0.10, 0]
        let colors = stops.map { color.copy(alpha: color.alpha * $0) ?? color } as CFArray
        let positions: [CGFloat] = [0, 0.12, 0.28, 0.41, 0.50, 0.59, 0.72, 0.88, 1]
        let size = sweep.isVertical ? CGSize(width: 1, height: textureWidth) : CGSize(width: textureWidth, height: 1)
        let alpha = appearance.isOpaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: positions),
            let bitmap = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace, bitmapInfo: alpha.rawValue
            )
        else { return nil }
        // Both ends match the flat backdrop. Over an opaque one the
        // compositor can move the strip without blending a pane-sized
        // translucent layer; over a clear one the strip is the only paint.
        bitmap.setFillColor(appearance.canvas)
        bitmap.fill(CGRect(origin: .zero, size: size))
        let end = CGPoint(x: sweep.isVertical ? 0 : size.width, y: sweep.isVertical ? size.height : 0)
        bitmap.drawLinearGradient(gradient, start: .zero, end: end, options: [])
        return bitmap.makeImage()
    }
}
