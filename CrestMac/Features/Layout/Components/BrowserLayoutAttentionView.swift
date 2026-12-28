import AppKit

/// A view behind a run of a layout that says whether the pointer or one of
/// its presses is in the run, and takes no press, scroll or drag itself.
@MainActor
final class BrowserLayoutAttentionView: NSView {
    // MARK: - Variables

    /// The run's hidden buttons, which wait for the pointer to leave.
    weak var run: BrowserLayoutHiddenButtons?
    /// Whether the pointer is over the run. A press that began there keeps it
    /// so wherever it goes until it lets go, as AppKit says nothing of the
    /// pointer leaving before that.
    private var holdsPointer = false
    private lazy var rest = NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
    /// Hears a press that began elsewhere leave the run.
    private lazy var passing = NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .enabledDuringMouseDrag, .activeAlways, .inVisibleRect],
        owner: self)

    /// Whether the pointer rests in the run, or a press that began in it or
    /// came over it is down.
    var isInUse: Bool {
        let isPressed = NSEvent.pressedMouseButtons != 0
        return holdsPointer ? isPressed || containsPointer : isPressed && containsPointer
    }

    private var containsPointer: Bool {
        guard let window else { return false }
        return visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    // MARK: - Initializers

    init() {
        super.init(frame: .zero)
        // A view doesn't clip by default, and its visible part, which the
        // tracking areas follow, would reach past the run over the page.
        clipsToBounds = true
        addTrackingArea(rest)
        addTrackingArea(passing)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Following the Pointer

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// AppKit says nothing of a pointer that rested here before the run did,
    /// only of its leaving, so the view looks for one, unless another window
    /// lies between.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard !holdsPointer, containsPointer, let window,
            NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber
        else { return }
        holdsPointer = true
    }

    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea === rest { holdsPointer = true }
    }

    override func mouseExited(with event: NSEvent) {
        if event.trackingArea === rest { holdsPointer = false }
        run?.settle()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A run taken off the window is left without a word.
        if window == nil { holdsPointer = false }
    }
}
