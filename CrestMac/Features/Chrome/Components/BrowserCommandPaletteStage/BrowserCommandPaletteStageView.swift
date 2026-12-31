import AppKit
import QuartzCore
import SwiftUI

/// The native view behind ``BrowserCommandPaletteStage``: the backdrop a click
/// outside the palette closes it from, and the palette's card over it, each a
/// piece that Core Animation moves.
///
/// SwiftUI lays the palette out once, in a hosting view of its own, where it
/// rests. Its arrival and departure, the backdrop's fade and the card's fade
/// as it drops the last few points into place, play on the pieces' layers at
/// the display's full rate, drawn from a spring, so SwiftUI lays out and draws
/// nothing while they play.
///
/// The backdrop starts with the frame the palette is asked for in. The card is
/// built on the turn after and arrives once it has been laid out and drawn, so
/// the time building it takes never eats into its motion.
@MainActor
final class BrowserCommandPaletteStageView<Palette: View>: NSView {
    // MARK: - Types

    typealias CardPiece = BrowserStageHostedPiece<CardRoot>

    /// What the card's hosting view shows: the palette while one shows or
    /// leaves, laid out in the stage's space, telling the stage where its card
    /// lies and leaving what lies behind it to the stage.
    struct CardRoot: View {
        let palette: Palette?
        /// Which opening of the palette this is: each starts the palette
        /// over, as SwiftUI would a palette it took away and showed again.
        let opening: Int
        let report: BrowserCommandPaletteCard.FrameReport

        var body: some View {
            ZStack {
                if let palette { palette.id(opening) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .coordinateSpace(.named(BrowserCommandPaletteCard.FrameReport.coordinateSpaceName))
            .environment(\.browserCommandPaletteDrawsBackdrop, false)
            .environment(\.browserCommandPaletteCardFrameReport, report)
        }
    }

    /// What a click outside the palette lands on, which closes it: the scrim
    /// that dims the window behind a palette centered over it, or nothing to
    /// see around one grown out of an address field.
    final class Backdrop: BrowserStagePiece {
        var dismiss: () -> Void = {}
        var color = NSColor.clear {
            didSet { if color != oldValue { needsDisplay = true } }
        }

        override var wantsUpdateLayer: Bool { true }

        override func updateLayer() {
            layer?.backgroundColor = color.cgColor
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { dismiss() }
        override func rightMouseDown(with event: NSEvent) { dismiss() }
        override func isAccessibilityElement() -> Bool { false }
    }

    // MARK: - Static Variables

    /// How far from its resting place the card shows as it arrives and
    /// leaves.
    private static var travel: CGFloat { 12 }

    // MARK: - Variables

    /// Closes the palette, from a click outside it.
    var dismiss: () -> Void {
        get { backdrop.dismiss }
        set { backdrop.dismiss = newValue }
    }
    /// Told once the palette has left and nothing of the stage shows.
    var didLeave: () -> Void = {}

    private let backdrop = Backdrop()
    private let card: CardPiece
    /// The palette the card shows next, until the card is built for it.
    private var arriving: Palette?
    /// Whether a palette shows, rather than leaving or gone.
    private var isShowing = false
    /// How many times a palette has opened on the stage, so one opened
    /// again as the last leaves never takes over the closed one's state.
    private var opening = 0
    /// Whether the card arrives from below its resting place, not above it.
    private var comesFromBelow = false
    /// The spring the palette arrives and leaves on, or nil where it comes
    /// and goes at once.
    private var spring: Spring?
    private var finishTimer: Timer?
    /// Hands a press on a page beside the palette to the page.
    private let pressLanding = BrowserPalettePressLanding()

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    /// How long one frame of the window's display lasts.
    private var frameStep: TimeInterval {
        1 / Double(max(60, window?.screen?.maximumFramesPerSecond ?? 60))
    }

    private var pieces: [BrowserStagePiece] { [backdrop, card] }

    /// Where the card arrives from and leaves to.
    private var cardAway: CGPoint { CGPoint(x: 0, y: comesFromBelow ? Self.travel : -Self.travel) }

    // MARK: - Initializers

    init() {
        card = CardPiece(CardRoot(palette: nil, opening: 0, report: BrowserCommandPaletteCard.FrameReport { _ in }))
        super.init(frame: .zero)
        card.host.rootView = CardRoot(palette: nil, opening: opening, report: report)
        // The card takes no presses until it tells the stage where it lies.
        card.pressRegion = .zero
        for piece in pieces {
            piece.isAway = true
            piece.fade(to: 0, at: 0, along: nil)
        }
        card.move(to: cardAway, at: 0, along: nil)
        addSubview(backdrop)
        addSubview(card)
    }

    required init?(coder: NSCoder) { nil }

    isolated deinit {
        finishTimer?.invalidate()
    }

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }

    override func isAccessibilityElement() -> Bool { false }

    // MARK: - Actions - Window

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        (window as? BrowserMacWindow)?.commandPaletteCard = card
        // A centered palette dims the page, and a press there only closes it.
        pressLanding.watch(backdrop) { [weak self] in
            self.map { $0.isShowing && $0.backdrop.color == .clear } ?? false
        } leave: { [weak self] in
            self?.dismiss()
        }
    }

    /// Lets go of everything the stage holds, as it leaves the window.
    func stop() {
        finishTimer?.invalidate()
        finishTimer = nil
        pressLanding.stop()
    }

    // MARK: - Actions - Content

    /// Shows `palette` over the window, arriving along `spring`, or takes the
    /// palette shown away along it when there is none. A scrim dims the
    /// window behind it where `scrim` gives its color. A palette leaves as it
    /// arrived, whatever the next would do.
    func show(_ palette: Palette?, scrim: NSColor?, fromBelow: Bool, along spring: Spring?) {
        self.spring = spring
        let time = CACurrentMediaTime()
        guard let palette else {
            guard isShowing else { return }
            isShowing = false
            arriving = nil
            leave(at: time)
            return
        }
        backdrop.color = scrim ?? .clear
        comesFromBelow = fromBelow
        backdrop.isAway = false
        card.isAway = false
        finishTimer?.invalidate()
        finishTimer = nil
        guard isShowing else {
            isShowing = true
            opening += 1
            (window as? BrowserMacWindow)?.commandPaletteCard = card
            backdrop.fade(to: 1, at: time, along: spring)
            backdrop.playIfNeeded(from: time, step: frameStep)
            if spring == nil || card.shownOpacity(at: time) > 0 {
                // A palette that comes at once, or comes back as it leaves,
                // shows from where it is.
                card.host.rootView = CardRoot(palette: palette, opening: opening, report: report)
                arrive(at: time)
            } else {
                card.move(to: cardAway, at: time, along: nil)
                arriving = palette
                DispatchQueue.main.async { [weak self] in self?.buildCard() }
            }
            return
        }
        if arriving != nil {
            arriving = palette
        } else {
            card.host.rootView = CardRoot(palette: palette, opening: opening, report: report)
        }
    }

    /// Starts the palette's departure now, ahead of SwiftUI taking it away,
    /// and sends it to the screen at once, before the window is drawn again
    /// without the palette.
    func leaveAtOnce() {
        guard isShowing else { return }
        isShowing = false
        arriving = nil
        leave(at: CACurrentMediaTime())
        CATransaction.flush()
    }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        for piece in pieces { piece.lie(at: bounds) }
        let time = CACurrentMediaTime()
        for piece in pieces { piece.playIfNeeded(from: time, step: frameStep) }
    }

    /// Builds the card for the palette asked for and draws it, then brings it
    /// in from when it is ready to show.
    private func buildCard() {
        guard isShowing, let palette = arriving else { return }
        arriving = nil
        card.host.rootView = CardRoot(palette: palette, opening: opening, report: report)
        layoutSubtreeIfNeeded()
        card.host.displayIfNeeded()
        arrive(at: CACurrentMediaTime())
    }

    /// Brings the card in from `time`.
    private func arrive(at time: TimeInterval) {
        card.fade(to: 1, at: time, along: spring)
        card.move(to: .zero, at: time, along: spring)
        for piece in pieces { piece.playIfNeeded(from: time, step: frameStep) }
    }

    /// Takes the palette away from `time`, out of the pointer's, VoiceOver's
    /// and the keyboard's way at once.
    private func leave(at time: TimeInterval) {
        backdrop.isAway = true
        card.isAway = true
        if let window, let responder = window.firstResponder as? NSView, responder.isDescendant(of: card) {
            window.makeFirstResponder(nil)
        }
        for piece in pieces { piece.fade(to: 0, at: time, along: spring) }
        card.move(to: cardAway, at: time, along: spring)
        for piece in pieces { piece.playIfNeeded(from: time, step: frameStep) }
        scheduleFinish()
    }

    /// Where the card tells the stage it lies, which it takes presses over.
    private var report: BrowserCommandPaletteCard.FrameReport {
        BrowserCommandPaletteCard.FrameReport { [weak self] frame in
            self?.card.pressRegion = frame
        }
    }

    // MARK: - Actions - Finishing

    /// Looks again once every piece has settled.
    private func scheduleFinish() {
        finishTimer?.invalidate()
        let now = CACurrentMediaTime()
        let end = pieces.compactMap(\.settlesAt).max() ?? now
        let timer = Timer(timeInterval: max(0, end - now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        RunLoop.main.add(timer, forMode: .common)
        finishTimer = timer
    }

    /// Ends the moves that have settled, and once the palette has left, takes
    /// it from the card and tells the window.
    private func finish() {
        finishTimer = nil
        let now = CACurrentMediaTime()
        for piece in pieces { piece.settle(at: now) }
        guard !isShowing else { return }
        guard pieces.allSatisfy({ $0.settlesAt == nil }) else {
            scheduleFinish()
            return
        }
        card.host.rootView = CardRoot(palette: nil, opening: opening, report: report)
        card.pressRegion = .zero
        didLeave()
    }
}
