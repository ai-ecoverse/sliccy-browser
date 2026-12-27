import AppKit
import SwiftUI

/// Whether a layout control's list stands open, the Space Selector's or the
/// Extensions button's, and where the control's plate is in growing into it
/// and folding back.
///
/// Opening grows the plate at once. Closing fades the rows first, then folds
/// the plate back onto the control, and only then takes the list away, so the
/// region keeps drawing it until it has folded. Picking a row glides the
/// selection to it as the list closes and the window switches Space. A
/// press on the control may also travel into the list, as a menu's does, and
/// pick the row it lets go over. While the list stands open, a click anywhere
/// else closes it, as a menu's does, and so does Escape.
@MainActor @Observable
final class BrowserLayoutPlatePresentation {
    // MARK: - Types

    /// Where the list stands in opening and closing.
    struct Phase: Equatable {
        static let closed = Phase(isListed: false, isGrown: false, showsRows: false)
        static let open = Phase(isListed: true, isGrown: true, showsRows: true)
        /// The rows have faded; the plate is about to fold.
        static let fading = Phase(isListed: true, isGrown: true, showsRows: false)
        /// The plate folds back onto the control.
        static let folding = Phase(isListed: true, isGrown: false, showsRows: false)

        /// Whether the region draws the list's plate.
        let isListed: Bool
        /// Whether the plate stands at the list's full size rather than the
        /// control's.
        let isGrown: Bool
        /// Whether the list's rows show.
        let showsRows: Bool
    }

    // MARK: - Variables

    private(set) var phase = Phase.closed
    /// Where the control that opened the list stands in the window, which
    /// the list grows out of, and how it stands there.
    private(set) var controlFrame = CGRect.zero
    private(set) var form = BrowserLayoutPieceForm.bar
    /// The row picked from the list, which the selection glides to.
    private(set) var pickedID: UUID?
    /// The row a held press is over, which letting go picks.
    private(set) var trackedID: UUID?
    /// Where the grown plate stands in the window, which the list reports.
    @ObservationIgnored var plateFrame = CGRect.zero
    /// Where each row of the list stands in the window, which the list
    /// reports, so a press that travels into it finds the row it is over.
    @ObservationIgnored var rowFrames: [UUID: CGRect] = [:]
    /// Whether a press on the control is held, and whether the list stood
    /// open as it began, so a click on the control closes a list it found
    /// open and keeps one it opened.
    @ObservationIgnored private var isPressing = false
    @ObservationIgnored private var pressFoundOpen = false

    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var monitor: Any?
    /// The window the list stands in, whose events alone close it.
    @ObservationIgnored private weak var window: NSWindow?

    var isOpen: Bool { phase == .open }

    // MARK: - Mutators

    /// Opens the list out of the control standing at `frame` in the window,
    /// or closes it while it stands open.
    func toggle(from frame: CGRect, form: BrowserLayoutPieceForm) {
        if isOpen { close() } else { open(from: frame, form: form) }
    }

    func open(from frame: CGRect, form: BrowserLayoutPieceForm) {
        pending?.cancel()
        controlFrame = frame
        self.form = form
        pickedID = nil
        phase = .open
        watchEvents()
    }

    /// Fades the rows, folds the plate, then takes the list away.
    func close() {
        guard phase.isListed, phase != .folding else { return }
        pending?.cancel()
        phase = .fading
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(CrestMotion.plateRowsOutTransition))
            guard !Task.isCancelled, let self else { return }
            self.phase = .folding
            try? await Task.sleep(for: .seconds(CrestMotion.plateMorphTransition))
            guard !Task.isCancelled else { return }
            self.finish()
        }
    }

    /// Picks `id`'s Space at once, so the switch starts with the click, and
    /// folds the list as its selection glides to the row.
    func pick(_ id: UUID, select: (UUID) -> Void) {
        guard isOpen else { return }
        pickedID = id
        select(id)
        close()
    }

    /// Folds the list and then does `action`, on the next turn of the main
    /// actor, as a row's action leads elsewhere.
    func close(then action: @escaping @MainActor () -> Void) {
        close()
        Task { @MainActor in
            await Task.yield()
            action()
        }
    }

    /// The control that opened the list moved, as the window or its layout
    /// did, and the list follows it.
    func controlMoved(to frame: CGRect) {
        if phase.isListed { controlFrame = frame }
    }

    /// Takes the list away at once, as when the editor opens over it or its
    /// region goes.
    func dismiss() {
        pending?.cancel()
        guard phase != .closed || monitor != nil else { return }
        finish()
    }

    private func finish() {
        phase = .closed
        pickedID = nil
        trackedID = nil
        rowFrames = [:]
        plateFrame = .zero
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    // MARK: - Mutators - Pressing

    /// A press on the control standing at `frame`, held at `point` in the
    /// window: as it begins it opens the list, or notes that the list stood
    /// open, and as it travels it marks the row it is over.
    func press(at point: CGPoint, from frame: CGRect, form: BrowserLayoutPieceForm) {
        if !isPressing {
            isPressing = true
            pressFoundOpen = isOpen
            if !isOpen { open(from: frame, form: form) }
        }
        let row = row(at: point)
        if row != trackedID { trackedID = row }
    }

    /// The press lets go at `point`, having `travelled` or stayed put. Over a
    /// row, it picks the row's Space with `select`. A click closes a list it
    /// found open and keeps one it opened; a press that travelled and lets go
    /// away from the control and the list closes it.
    func release(at point: CGPoint, travelled: Bool, select: (UUID) -> Void) {
        let foundOpen = pressFoundOpen
        endPress()
        guard isOpen else { return }
        if let row = row(at: point) {
            pick(row, select: select)
        } else if travelled ? !plateFrame.contains(point) && !controlFrame.contains(point) : foundOpen {
            close()
        }
    }

    /// The press is over, let go or taken away, and marks no row.
    func endPress() {
        isPressing = false
        pressFoundOpen = false
        if trackedID != nil { trackedID = nil }
    }

    /// The row the plate shows at `point` in the window, if any: never one
    /// under the control's own row.
    private func row(at point: CGPoint) -> UUID? {
        guard isOpen, plateFrame.contains(point), !controlFrame.contains(point) else { return nil }
        return rowFrames.first { $0.value.contains(point) }?.key
    }

    // MARK: - Mutators - Events

    /// Closes the list on a click outside it and on Escape, taking the event
    /// for itself. A click on the control is left to the control, which
    /// closes it.
    private func watchEvents() {
        window = NSApp.currentEvent?.window ?? NSApp.keyWindow
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) {
            [weak self] event in
            // Monitors run on the main thread, where the event arrives.
            nonisolated(unsafe) let event = event
            let takes = MainActor.assumeIsolated { self?.takes(event) ?? false }
            return takes ? nil : event
        }
    }

    /// Whether `event` closes the list, which then takes it.
    private func takes(_ event: NSEvent) -> Bool {
        guard isOpen, event.window === window else { return false }
        if event.type == .keyDown {
            guard BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .escape else { return false }
            close()
            return true
        }
        guard let content = event.window?.contentView else { return false }
        let point = CGPoint(x: event.locationInWindow.x, y: content.bounds.height - event.locationInWindow.y)
        if plateFrame.contains(point) || controlFrame.contains(point) { return false }
        close()
        return true
    }
}
