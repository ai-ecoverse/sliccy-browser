import AppKit
import QuartzCore
import SwiftUI

/// The native view behind ``BrowserChromeMorphStage``: two pieces that take
/// turns, one showing the content for the current key and the other the
/// content for the last key on its way out.
///
/// Each piece shows its content in a hosting view of its own, laid out once,
/// and Core Animation plays its travel and fade on its layer, drawn from the
/// stage's spring, at the display's full rate. Content on its way out keeps
/// out of the pointer's, VoiceOver's and the keyboard's way, and the piece
/// lets it go once it has left.
@MainActor
final class BrowserChromeMorphStageView<Key: Equatable, Content: View>: NSView {
    // MARK: - Types

    /// What a piece's hosting view shows: the content for its key, in the
    /// environment of the view the stage stands in, or nothing.
    struct Root: View {
        let key: Key?
        let content: (Key) -> Content
        let environment: EnvironmentValues

        var body: some View {
            if let key {
                content(key).environment(\.self, environment)
            }
        }
    }

    /// A piece of the stage, showing the content for one key.
    final class Piece: BrowserStagePiece {
        let host: NSHostingController<Root>

        /// The key the piece shows the content for, or nil while it shows
        /// nothing.
        var key: Key? { host.rootView.key }

        init(_ root: Root) {
            host = NSHostingController(rootView: root)
            super.init()
            // The piece sizes its hosting view; nothing in it measures itself
            // or keeps out of the window's safe area.
            host.sizingOptions = []
            host.safeAreaRegions = []
            addSubview(host.view)
        }

        required init?(coder: NSCoder) { nil }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            if host.view.frame != bounds { host.view.frame = bounds }
        }
    }

    // MARK: - Variables

    /// The piece showing the content for the current key.
    private var shown: Piece
    /// The piece the content for the last key leaves in.
    private var leaving: Piece
    /// How tall the leaving piece was as it started to leave.
    private var leavingHeight: CGFloat = 0
    private var content: (Key) -> Content
    private var environment: EnvironmentValues
    private var finishTimer: Timer?

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    // MARK: - Initializers

    init(key: Key, content: @escaping (Key) -> Content, environment: EnvironmentValues) {
        self.content = content
        self.environment = environment
        shown = Piece(Root(key: key, content: content, environment: environment))
        leaving = Piece(Root(key: nil, content: content, environment: environment))
        super.init(frame: .zero)
        clipsToBounds = false
        leaving.isAway = true
        leaving.fade(to: 0, at: 0, along: nil)
        addSubview(leaving)
        addSubview(shown)
    }

    required init?(coder: NSCoder) { nil }

    isolated deinit {
        finishTimer?.invalidate()
    }

    // MARK: - Actions - Reading

    /// The stage's size for `proposal`: as wide as it is offered, and as tall
    /// as the content for the current key.
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let fitted = shown.host.sizeThatFits(
            in: CGSize(width: proposal.width ?? .infinity, height: proposal.height ?? .infinity))
        return CGSize(width: proposal.width ?? fitted.width, height: fitted.height)
    }

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }

    override func isAccessibilityElement() -> Bool { false }

    // MARK: - Actions - Window

    /// Lets go of everything the stage holds, as it leaves the window.
    func stop() {
        finishTimer?.invalidate()
        finishTimer = nil
    }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        shown.lie(at: bounds)
        leaving.lie(
            at: NSRect(x: 0, y: 0, width: bounds.width, height: leaving.key == nil ? bounds.height : leavingHeight))
        let time = CACurrentMediaTime()
        let step = BrowserStagePiece.frameStep(on: window?.screen)
        shown.playIfNeeded(from: time, step: step)
        leaving.playIfNeeded(from: time, step: step)
    }

    // MARK: - Actions - Content

    /// Shows the content for `key` in `environment`. A key other than the
    /// one shown sends the content shown away toward its travel and brings
    /// the content for `key` in from its own, along `spring`.
    func show(
        _ key: Key, content: @escaping (Key) -> Content, environment: EnvironmentValues,
        travel: (Key) -> CGPoint, along spring: Spring?
    ) {
        self.content = content
        self.environment = environment
        guard key != shown.key else {
            refresh(shown)
            refresh(leaving)
            return
        }
        let time = CACurrentMediaTime()
        swap(&shown, &leaving)
        leavingHeight = leaving.frame.height
        if let leavingKey = leaving.key {
            leave(leaving, toward: travel(leavingKey), at: time, along: spring)
        }
        arrive(shown, showing: key, from: travel(key), at: time, along: spring)
        refresh(leaving)
        needsLayout = true
        scheduleFinish()
    }

    /// Gives `piece` the content and environment the stage last took, for
    /// the key it shows.
    private func refresh(_ piece: Piece) {
        guard let key = piece.key else { return }
        piece.host.rootView = Root(key: key, content: content, environment: environment)
    }

    /// Brings `piece` in with the content for `key`, from `travel` unless it
    /// is still on its way out, where it turns back from where it is.
    private func arrive(
        _ piece: Piece, showing key: Key, from travel: CGPoint, at time: TimeInterval, along spring: Spring?
    ) {
        piece.host.rootView = Root(key: key, content: content, environment: environment)
        piece.isAway = false
        if piece.shownOpacity(at: time) == 0 {
            piece.move(to: travel, at: time, along: nil)
        }
        piece.fade(to: 1, at: time, along: spring)
        piece.move(to: .zero, at: time, along: spring)
        addSubview(piece, positioned: .above, relativeTo: leaving)
    }

    /// Sends `piece` away toward `travel` as it fades, out of the pointer's,
    /// VoiceOver's and the keyboard's way at once.
    private func leave(_ piece: Piece, toward travel: CGPoint, at time: TimeInterval, along spring: Spring?) {
        piece.isAway = true
        if let window, let responder = window.firstResponder as? NSView, responder.isDescendant(of: piece) {
            window.makeFirstResponder(nil)
        }
        piece.fade(to: 0, at: time, along: spring)
        piece.move(to: travel, at: time, along: spring)
    }

    // MARK: - Actions - Finishing

    /// Looks again once both pieces have settled.
    private func scheduleFinish() {
        finishTimer?.invalidate()
        let now = CACurrentMediaTime()
        let end = [shown.settlesAt, leaving.settlesAt].compactMap(\.self).max() ?? now
        let timer = Timer(timeInterval: max(0, end - now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        RunLoop.main.add(timer, forMode: .common)
        finishTimer = timer
    }

    /// Ends the moves that have settled, and lets go of the content that
    /// has left.
    private func finish() {
        finishTimer = nil
        let time = CACurrentMediaTime()
        shown.settle(at: time)
        leaving.settle(at: time)
        guard shown.settlesAt == nil, leaving.settlesAt == nil else {
            scheduleFinish()
            return
        }
        leaving.host.rootView = Root(key: nil, content: content, environment: environment)
        needsLayout = true
    }
}
