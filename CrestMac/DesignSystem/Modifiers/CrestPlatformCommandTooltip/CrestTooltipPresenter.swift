import AppKit
import SwiftUI

/// Shows the tooltip of the control the pointer rests on, one at a time, as
/// the system shows its own: after the same rest, sooner once another has just
/// left, and gone with a press, a key, a scroll, the window or the app, not to
/// return until the pointer comes back to the control.
@MainActor
final class CrestTooltipPresenter: NSObject {
    // MARK: - Static Variables

    static let shared = CrestTooltipPresenter()

    /// How long the pointer rests before the system shows a tooltip.
    private static let rest: Duration = .milliseconds(1500)
    /// How long it rests while the person reads one control after another.
    private static let quickRest: Duration = .milliseconds(500)
    /// How soon after a tooltip left the next one comes sooner.
    private static let quickSpan: Duration = .milliseconds(500)
    /// How long a tooltip stays under a pointer that never moves away.
    private static let longestStay: Duration = .seconds(10)
    private static let maximumWidth: CGFloat = 280
    private static let gap = CrestSpacing.small
    private static let windowInset = CrestSpacing.extraSmall

    // MARK: - Variables

    private weak var anchor: CrestTooltipAnchorView?
    private var panel: CrestTooltipPanel?
    /// The rest before the tooltip shows, then its stay.
    private var timer: Task<Void, Never>?
    private var eventMonitor: Any?
    private var lastLeft: ContinuousClock.Instant?

    private var delay: Duration {
        guard let lastLeft, lastLeft.duration(to: .now) < Self.quickSpan else { return Self.rest }
        return Self.quickRest
    }

    // MARK: - Actions - Presentation

    /// Waits for the pointer to rest on `anchor`'s control, then shows its
    /// tooltip.
    func enter(_ anchor: CrestTooltipAnchorView) {
        dismiss()
        self.anchor = anchor
        watch(anchor.window)
        after(delay) { $0.show() }
    }

    /// Puts `anchor`'s tooltip away, or the wait for it.
    func leave(_ anchor: CrestTooltipAnchorView) {
        guard self.anchor === anchor else { return }
        dismiss()
    }

    private func show() {
        guard let anchor, let window = anchor.window, window.isVisible, NSApp.isActive,
            NSEvent.pressedMouseButtons == 0, anchor.isUnderPointer
        else { return dismiss() }
        let target = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let (bounds, screen) = Self.room(around: window)
        let margin = CrestTooltipBubble.margin
        let tooltip = anchor.shownTooltip
        let measured = CrestTooltipBubble(tooltip: tooltip, growsFrom: .top)
        let fitted = NSHostingController(rootView: measured.environment(\.locale, anchor.locale))
            .sizeThatFits(in: CGSize(width: Self.maximumWidth + 2 * margin, height: .greatestFiniteMagnitude))
        let size = CGSize(width: ceil(fitted.width) - 2 * margin, height: ceil(fitted.height) - 2 * margin)
        let crowd = anchor.crowd?.frame(in: window)
        let opensBeside = crowd != nil && anchor.crowd?.axis == .horizontal
        let place =
            opensBeside
            ? Self.place(size, beside: target, past: crowd ?? target, in: bounds, orElse: screen)
            : Self.place(
                size, under: target, past: crowd ?? target, pointer: NSEvent.mouseLocation, in: bounds, orElse: screen)
        let frame = place.frame
        let shown = CrestTooltipBubble(tooltip: tooltip, growsFrom: place.growsFrom)
        let content = NSHostingView(rootView: shown.environment(\.locale, anchor.locale))
        content.sizingOptions = []
        let panel = CrestTooltipPanel(showing: content, in: frame.insetBy(dx: -margin, dy: -margin))
        panel.appearance = window.effectiveAppearance
        window.addChildWindow(panel, ordered: .above)
        self.panel = panel
        after(Self.longestStay) { $0.dismiss() }
    }

    private func dismiss() {
        timer?.cancel()
        timer = nil
        stopWatching()
        anchor = nil
        guard let panel else { return }
        self.panel = nil
        lastLeft = .now
        panel.parent?.removeChildWindow(panel)
        panel.close()
    }

    private func after(_ duration: Duration, _ action: @escaping @MainActor (CrestTooltipPresenter) -> Void) {
        timer = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    // MARK: - Actions - Placement

    /// What a tooltip in `window` may cover: the window, or the one a popover
    /// or panel belongs to, as far as its screen shows it, and the whole of
    /// that screen, for a tooltip with no room in what shows of the window.
    private static func room(around window: NSWindow) -> (window: CGRect, screen: CGRect) {
        let outermost = sequence(first: window, next: \.parent).reduce(window) { $1 }
        let screen = outermost.screen?.visibleFrame ?? outermost.frame
        let shown = outermost.frame.intersection(screen)
        return (
            (shown.isEmpty ? outermost.frame : shown).insetBy(dx: windowInset, dy: windowInset),
            screen.insetBy(dx: windowInset, dy: windowInset)
        )
    }

    /// A tooltip of `size` centered under `target`, or under the pointer for a
    /// control wider than the tooltip, below all of `crowd`, or over it where
    /// the room ends below, and the edge it grows from. It takes `wider` where
    /// the room holds it on neither side.
    private static func place(
        _ size: CGSize, under target: CGRect, past crowd: CGRect, pointer: CGPoint, in room: CGRect,
        orElse wider: CGRect? = nil
    ) -> (frame: CGRect, growsFrom: UnitPoint) {
        let center = target.width > size.width ? pointer.x : target.midX
        let below = crowd.minY - gap - size.height
        if let wider, below < room.minY, crowd.maxY + gap + size.height > room.maxY {
            return place(size, under: target, past: crowd, pointer: pointer, in: wider)
        }
        let y = below >= room.minY ? below : min(crowd.maxY + gap, room.maxY - size.height)
        let x = max(room.minX, min(center - size.width / 2, room.maxX - size.width))
        return (CGRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: size), y == below ? .top : .bottom)
    }

    /// A tooltip of `size` level with the middle of `target`, past the side of
    /// `crowd` that has more of the room, or of `wider` where that runs short,
    /// and the edge it grows from.
    private static func place(
        _ size: CGSize, beside target: CGRect, past crowd: CGRect, in room: CGRect, orElse wider: CGRect? = nil
    ) -> (frame: CGRect, growsFrom: UnitPoint) {
        let isRight = room.maxX - crowd.maxX >= crowd.minX - room.minX
        let past = isRight ? crowd.maxX + gap : crowd.minX - gap - size.width
        if let wider, past < room.minX || past + size.width > room.maxX {
            return place(size, beside: target, past: crowd, in: wider)
        }
        let x = max(room.minX, min(past, room.maxX - size.width))
        let y = max(room.minY, min(target.midY - size.height / 2, room.maxY - size.height))
        // The screen counts from the left, and what the bubble draws from its
        // leading edge.
        return (
            CGRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: size),
            isRight == CrestPlatformLayout.readsRightToLeft ? .trailing : .leading
        )
    }

    // MARK: - Actions - Observation

    /// Ends the tooltip with whatever the person does next in the app, or once
    /// `window` moves, changes or goes.
    private func watch(_ window: NSWindow?) {
        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel]
        ) { [weak self] event in
            self?.dismiss()
            return event
        }
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(end), name: NSApplication.didResignActiveNotification, object: nil)
        for name in [
            NSWindow.didResignKeyNotification, NSWindow.willCloseNotification, NSWindow.willMoveNotification,
            NSWindow.didResizeNotification, NSWindow.willMiniaturizeNotification,
        ] {
            center.addObserver(self, selector: #selector(end), name: name, object: window)
        }
    }

    private func stopWatching() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func end(_ notification: Notification) {
        dismiss()
    }
}

/// The window a tooltip is drawn in, over the page and everything else in the
/// window it belongs to. It never takes the keyboard, a press or a place in
/// what assistive technology reads.
@MainActor
private final class CrestTooltipPanel: NSPanel {
    // MARK: - Variables

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: - Initializers

    init(showing content: NSView, in frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = true
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        contentView = content
        setFrame(frame, display: false)
    }

    // MARK: - Actions - Accessibility

    override func isAccessibilityElement() -> Bool { false }
}
