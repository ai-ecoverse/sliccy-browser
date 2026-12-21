import AppKit
import SwiftUI

/// A view behind a sidebar row that says whether the pointer is over it, and
/// takes no press, scroll or drag itself.
///
/// A list scrolls its rows under a still pointer and hands a row's views to
/// another row, so an event can arrive after the row it was about has gone
/// elsewhere. The view therefore reads where the pointer is now rather than
/// trust the event, and looks again whenever the row or what it shows moves.
@MainActor
final class BrowserRowHoverTrackingView: NSView {
    // MARK: - Variables

    /// The row's hover, which the row also clears itself as it moves or shows
    /// another tab.
    private var isHovering: Binding<Bool>
    /// What the view last said, which the row may have cleared since.
    private var lastReported = false
    private var isCheckPending = false

    /// Whether the pointer lies on the part of the row that shows.
    private var containsPointer: Bool {
        guard let window else { return false }
        let location = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        // The bounds rule out nearly every row before the costlier visible
        // rectangle, which is empty while the row is hidden.
        return bounds.contains(location) && visibleRect.contains(location)
    }

    /// Whether the pointer rests on the row with no event to say it came: no
    /// button is held, as a press belongs to the row it began on, and no
    /// other window lies between.
    private var findsPointer: Bool {
        guard containsPointer, NSEvent.pressedMouseButtons == 0, let window else { return false }
        return NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
    }

    // MARK: - Initializers

    init(isHovering: Binding<Bool>) {
        self.isHovering = isHovering
        super.init(frame: .zero)
        // One area for the view's life: `.inVisibleRect` keeps it on what
        // shows of the row. Active always, as SwiftUI's own hover is.
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Following the Row

    /// The row drew again, maybe elsewhere or for another tab, and may have
    /// cleared a hover the pointer never left.
    func rowDidUpdate(isHovering: Binding<Bool>) {
        self.isHovering = isHovering
        if lastReported { checkSoon() }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // The row moved, as it does when the list scrolls.
        if containsPointer != lastReported { checkSoon() }
    }

    override func viewDidHide() {
        super.viewDidHide()
        if lastReported { checkSoon() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if lastReported { checkSoon() }
    }

    // MARK: - Actions - Following the Pointer

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) { report(containsPointer) }

    override func mouseMoved(with event: NSEvent) { report(containsPointer) }

    /// A late exit can reach a row that has since come under the pointer.
    override func mouseExited(with event: NSEvent) { report(findsPointer) }

    // MARK: - Actions - Reporting

    /// Looks for the pointer on the next turn, once SwiftUI's update and the
    /// list's layout, which no state may change during, are done.
    private func checkSoon() {
        guard !isCheckPending else { return }
        isCheckPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isCheckPending = false
            report(isHovering.wrappedValue ? containsPointer : findsPointer)
        }
    }

    private func report(_ isOver: Bool) {
        lastReported = isOver
        if isHovering.wrappedValue != isOver { isHovering.wrappedValue = isOver }
    }
}
