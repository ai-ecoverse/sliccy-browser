import AppKit
import SwiftUI

/// A line of a layout piece that scrolls sideways, which a mouse wheel's
/// ticks scroll sideways too, as they do with Shift held: a wheel with no
/// sideways axis reaches the chips past the line's ends. A trackpad's
/// swipes keep their own way, and a line whose chips all fit lets every tick
/// go on.
///
/// Applied to the scroll view's content, where its probe finds the scroll
/// view it lies in.
struct BrowserLayoutSidewaysWheel: ViewModifier {
    func body(content: Content) -> some View {
        content.background { BrowserLayoutSidewaysWheelProbe() }
    }
}

/// A view laid behind a sideways scroll view's content, which hands the
/// scroll view the wheel's ticks over it.
private struct BrowserLayoutSidewaysWheelProbe: NSViewRepresentable {
    func makeNSView(context: Context) -> BrowserLayoutSidewaysWheelView {
        BrowserLayoutSidewaysWheelView()
    }

    func updateNSView(_ view: BrowserLayoutSidewaysWheelView, context: Context) {
        view.connectSoon()
    }

    static func dismantleNSView(_ view: BrowserLayoutSidewaysWheelView, coordinator: ()) {
        view.disconnect()
    }
}

/// Watches the window's wheel for ticks over the scroll view it lies in,
/// and hands each one to it turned sideways.
@MainActor
final class BrowserLayoutSidewaysWheelView: NSView {
    // MARK: - Static Variables

    /// Each of a wheel event's down fields, with the sideways field it moves to.
    private static let integerAxes: [(down: CGEventField, across: CGEventField)] = [
        (.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2),
        (.scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2),
    ]
    private static let fixedAxes: [(down: CGEventField, across: CGEventField)] = [
        (.scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2)
    ]

    // MARK: - Variables

    private weak var scrollView: NSScrollView?
    private var monitor: Any?
    private var connectionScheduled = false

    isolated deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    // MARK: - Actions - Layout

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { disconnect() } else { connectSoon() }
    }

    // MARK: - Actions - Connecting

    /// Finds the scroll view the probe lies in, once the pass that placed it
    /// is done, and starts watching the wheel over it.
    func connectSoon() {
        guard monitor == nil, !connectionScheduled else { return }
        connectionScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            connectionScheduled = false
            guard window != nil, monitor == nil, let scrollView = enclosingScrollView else { return }
            self.scrollView = scrollView
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event) ?? event
            }
        }
    }

    func disconnect() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        scrollView = nil
    }

    // MARK: - Actions - Wheel

    /// Hands a wheel's tick over the line to it, turned sideways, and lets
    /// every other scroll go on.
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let scrollView, event.window === scrollView.window,
            !event.hasPreciseScrollingDeltas, event.phase.isEmpty, event.momentumPhase.isEmpty,
            abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
            overflows(scrollView), isOver(scrollView, event),
            let sideways = Self.sideways(event)
        else { return event }
        scrollView.scrollWheel(with: sideways)
        return nil
    }

    /// Whether the line's chips run past its ends, so it scrolls at all.
    private func overflows(_ scrollView: NSScrollView) -> Bool {
        guard let documentView = scrollView.documentView else { return false }
        return documentView.frame.width > scrollView.contentView.bounds.width + 0.5
    }

    private func isOver(_ scrollView: NSScrollView, _ event: NSEvent) -> Bool {
        !scrollView.isHiddenOrHasHiddenAncestor
            && scrollView.bounds.contains(scrollView.convert(event.locationInWindow, from: nil))
    }

    /// `event` with its up and down moved to its sideways axis, as the
    /// system does for a tick with Shift held.
    private static func sideways(_ event: NSEvent) -> NSEvent? {
        guard let wheel = event.cgEvent?.copy() else { return nil }
        for axis in integerAxes {
            wheel.setIntegerValueField(axis.across, value: wheel.getIntegerValueField(axis.down))
            wheel.setIntegerValueField(axis.down, value: 0)
        }
        for axis in fixedAxes {
            wheel.setDoubleValueField(axis.across, value: wheel.getDoubleValueField(axis.down))
            wheel.setDoubleValueField(axis.down, value: 0)
        }
        return NSEvent(cgEvent: wheel)
    }
}
