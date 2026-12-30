import AppKit

/// Owns hover across a surface over the window: the sidebar's full region,
/// including its leading inset and, for a floating card, an exit margin over
/// the page beside it, a bar or side that hides until pointed at, or an
/// address field holding buttons that do.
///
/// Hover is the pointer resting on the region, held open for as long as
/// something the surface opened is still in use: a menu started inside it, a
/// popover or sheet it presented, an extension popup that took the keyboard
/// from its window, a field of its own being typed into, a drag of its edge
/// that resizes it, or a list of its own out over the page. A hold only keeps
/// a hover the pointer started; it never reveals the surface on its own.
///
/// A surface the pointer brought out comes all the way out before the pointer
/// can let it go again, so a reveal never turns back halfway and a pointer
/// still on its way has time to reach it. Once the slide is over, the hover
/// follows the pointer again.
///
/// A surface that comes and goes with the pointer hides off an edge of the
/// window. A pointer that leaves the window through that edge keeps it out,
/// as the exit margin does, for as long as it stays out of the window,
/// wherever it goes there; back over the page, the hover lets go after the
/// hold's usual delay. One that leaves through any other edge, toward the
/// Dock or the page's side, has gone on to something else, and the surface
/// goes.
///
/// Menu tracking can leave an exit queued after the pointer has returned to
/// the surface. Sample the current position instead of trusting that event.
@MainActor
final class BrowserSurfaceHoverTrackingView: NSView {
    // MARK: - Static Variables

    /// How long the region stays held after its last hold lets go. A menu item
    /// or a popover often opens its successor — a popover, a sheet, a rename
    /// field — a moment after it closes, and the surface that anchors it
    /// should still be there when it arrives.
    static let holdReleaseDelay: TimeInterval = 0.15
    /// How often the view reads the pointer while no event reports it: about a
    /// frame at 30 Hz.
    private static let untrackedPointerInterval: Duration = .milliseconds(33)

    // MARK: - Variables

    var onHoverChange: @MainActor @Sendable (Bool) -> Void
    /// Whether the pointer brought the surface out by reaching the window
    /// edge, so it was already on its way in before the region slid under it.
    ///
    /// Each such reveal starts a new hover. The pointer can touch the edge
    /// again while the surface it just left is still sliding away, and the
    /// same region comes back with the exit it already reported; leaving
    /// again would repeat that report and never reach the surface.
    var isRevealedByPointer = false {
        didSet {
            guard isRevealedByPointer, !oldValue else { return }
            lastReportedHover = nil
            holdWhileRevealing()
        }
    }

    /// Whether something of the surface's own that AppKit doesn't report
    /// holds the hover: its edge being dragged to resize it, which carries
    /// the pointer past the region as the surface follows it, or a list it
    /// opened over the page.
    var isHeld = false {
        didSet {
            guard oldValue, !isHeld else { return }
            beginHoldRelease()
        }
    }

    /// The window's edge the surface hides off, where it comes and goes with
    /// the pointer, as AppKit names the view's edges; nil for one that stays.
    var hidingEdge: CGRectEdge?
    /// How long a surface the pointer brought out takes to come all the way
    /// out.
    var revealHold: Duration = .zero

    private let notificationCenter: NotificationCenter
    private let pointerLocation: @MainActor () -> NSPoint
    private let heldPopovers = NSHashTable<NSPopover>.weakObjects()
    private let heldWindows = NSHashTable<NSWindow>.weakObjects()
    private var trackingArea: NSTrackingArea?
    private var surfaceTrackingArea: NSTrackingArea?
    private var exitMargin: CGFloat = 0
    private var exitEdge: CGRectEdge = .maxXEdge
    private var firstResponderObservation: NSKeyValueObservation?
    private var trackingMenus: Set<ObjectIdentifier> = []
    private var holdReleaseRevision = 0
    private var isReleasingHold = false
    /// Whether the surface the pointer brought out is still sliding in.
    private var isRevealing = false
    private var revealRevision = 0
    private var lastReportedHover: Bool?
    /// Whether the pointer left the window through the edge the surface hides
    /// off and has not come back in since.
    private var hasLeftThroughHidingEdge = false
    /// Samples the pointer while no tracking area reports it: out of the
    /// window until it comes back, and on a surface the system's title bar
    /// may cover.
    private var untrackedWatch: Task<Void, Never>?

    /// Whether the pointer is on the region, counting the exit margin only for
    /// a hover already under way: the margin keeps the surface out, but never
    /// brings it out.
    private var isPointerInside: Bool {
        isPointer(in: lastReportedHover == true ? trackedRect : surfaceRect)
    }

    /// Whether the pointer rests on a surface that hides off an edge of a
    /// window in full screen. The system's title bar slides down over it there
    /// with the menu bar and takes the pointer in a window of its own, so no
    /// tracking area here hears the pointer leave from under it.
    private var isPointerInsideUntracked: Bool {
        hidingEdge != nil && window?.styleMask.contains(.fullScreen) == true && isPointerInside
    }

    private var isPointerOnSurface: Bool {
        isPointer(in: surfaceRect)
    }

    /// Whether the pointer that revealed the surface has gone somewhere a
    /// slide-in cannot explain: out of the window through any edge but the
    /// one it hides off, or into another app. It can get there before the
    /// region first reports it inside, and nothing in the region reports an
    /// exit it never saw an entry for.
    private var hasRevealingPointerLeft: Bool {
        guard isRevealedByPointer, let window else { return false }
        return !window.isKeyWindow || (!window.frame.contains(pointerLocation()) && !isPointerBeyondHidingEdge)
    }

    /// Whether the pointer is out of the key window after leaving it through
    /// the edge the surface hides off, wherever it has gone since. Only a
    /// surface with such an edge, a floating card or a bar or side that
    /// hides until pointed at, comes and goes with the pointer.
    private var isPointerBeyondHidingEdge: Bool {
        guard let hidingEdge, let window, window.isKeyWindow, !isHiddenOrHasHiddenAncestor else { return false }
        let location = pointerLocation()
        let frame = window.frame
        guard !frame.contains(location) else { return false }
        return hasLeftThroughHidingEdge || Self.isPast(hidingEdge, of: frame, at: location)
    }

    /// Whether the pointer out past the edge the surface hides off keeps the
    /// surface out: for a hover under way, or for the pointer that has just
    /// brought it out, as with the exit margin, never to bring it out.
    private var isPointerHeldOutside: Bool {
        (lastReportedHover == true || (lastReportedHover == nil && isRevealedByPointer))
            && isPointerBeyondHidingEdge
    }

    private var isHeldOpen: Bool {
        isHeld
            || !trackingMenus.isEmpty
            || !heldPopovers.allObjects.isEmpty
            || !heldWindows.allObjects.isEmpty
            || isReleasingHold
            || isRevealing
            || isEditingInside
    }

    /// Whether a field of the surface's own is being typed into. The window's
    /// field editor stands in for whichever text field it is editing, and web
    /// content never answers as one.
    private var isEditingInside: Bool {
        guard let window, let editor = window.firstResponder as? NSTextView else { return false }
        let field = editor.isFieldEditor ? (editor.delegate as? NSView) ?? editor : editor
        guard field.window === window, !field.isHiddenOrHasHiddenAncestor else { return false }
        // Contained rather than overlapping: a floating card covers part of the
        // page, and a field of the page's own chrome lying partly beneath it is
        // not one of the surface's.
        return surfaceRect.contains(convert(field.convert(field.bounds, to: nil), from: nil))
    }

    private var trackedRect: NSRect {
        bounds.intersection(visibleRect)
    }

    /// The part of the region over the surface itself, without the exit
    /// margin over the page beside it.
    private var surfaceRect: NSRect {
        bounds.divided(atDistance: exitMargin, from: exitEdge).remainder.intersection(visibleRect)
    }

    // MARK: - Initializers

    init(
        notificationCenter: NotificationCenter = .default,
        pointerLocation: @escaping @MainActor () -> NSPoint = { NSEvent.mouseLocation },
        onHoverChange: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        self.notificationCenter = notificationCenter
        self.pointerLocation = pointerLocation
        self.onHoverChange = onHoverChange
        super.init(frame: .zero)
        // Modern NSView instances do not clip by default. Without this,
        // inVisibleRect can track the window beyond the surface's bounds.
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    isolated deinit {
        untrackedWatch?.cancel()
    }

    // MARK: - Actions - Hover

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        notificationCenter.removeObserver(self)
        firstResponderObservation = nil
        trackingMenus.removeAll()
        stopWatchingUntracked()
        heldPopovers.removeAllObjects()
        heldWindows.removeAllObjects()
        holdReleaseRevision += 1
        isReleasingHold = false
        lastReportedHover = nil
        hasLeftThroughHidingEdge = false
        guard let window else { return }
        let observations: [(Selector, Notification.Name, NSWindow?)] = [
            (#selector(menuTrackingBegan), NSMenu.didBeginTrackingNotification, nil),
            (#selector(menuTrackingEnded), NSMenu.didEndTrackingNotification, nil),
            (#selector(popoverWillShow), NSPopover.willShowNotification, nil),
            (#selector(popoverWillClose), NSPopover.willCloseNotification, nil),
            (#selector(anyWindowWillClose), NSWindow.willCloseNotification, nil),
            (#selector(windowResignedKey), NSWindow.didResignKeyNotification, window),
            (#selector(windowBecameKey), NSWindow.didBecomeKeyNotification, window),
        ]
        for (selector, name, object) in observations {
            notificationCenter.addObserver(self, selector: selector, name: name, object: object)
        }
        firstResponderObservation = window.observe(\.firstResponder) { [weak self] _, _ in
            // Settle after the field editor finishes taking over or handing back.
            DispatchQueue.main.async { [weak self] in
                self?.refreshPointerHover()
            }
        }
        // A surface that never changes size, as a bar's, would otherwise
        // wait for AppKit to ask before it tracks anything.
        updateTrackingAreas()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingArea = area
        if let surfaceTrackingArea {
            removeTrackingArea(surfaceTrackingArea)
            self.surfaceTrackingArea = nil
        }
        // A pointer that comes onto the surface from the exit margin never
        // leaves the whole region, so the surface itself reports the entry.
        if exitMargin > 0 {
            let surfaceArea = NSTrackingArea(
                rect: bounds.divided(atDistance: exitMargin, from: exitEdge).remainder,
                options: [.mouseEnteredAndExited, .activeInKeyWindow],
                owner: self
            )
            addTrackingArea(surfaceArea)
            surfaceTrackingArea = surfaceArea
        }
        schedulePointerRefresh()
    }

    override func mouseEntered(with event: NSEvent) {
        refreshPointerHover()
    }

    override func mouseExited(with event: NSEvent) {
        refreshPointerHover()
    }

    func refreshPointerHover() {
        guard window != nil else { return }
        hasLeftThroughHidingEdge = isPointerBeyondHidingEdge
        releaseWindowsNoLongerShown()
        let isOutside = isPointerHeldOutside
        followPointer(untracked: isOutside || isPointerInsideUntracked)
        let isHovering = isPointerInside || isOutside || (lastReportedHover == true && isHeldOpen)
        // A newly revealed surface starts offscreen while it slides in.
        // Absence before its first entry is not a pointer exit, unless the
        // pointer that revealed it has already left the window for somewhere
        // else, which counts once the slide is over.
        guard isHovering || lastReportedHover != nil || (hasRevealingPointerLeft && !isRevealing) else { return }
        guard isHovering != lastReportedHover else { return }
        lastReportedHover = isHovering
        onHoverChange(isHovering)
    }

    /// Watches the pointer while it is out past the edge the surface hides
    /// off, or under the system's title bar. Once it is back over the page,
    /// the hover lets go after the hold's usual delay, as when any other hold
    /// ends.
    private func followPointer(untracked isUntracked: Bool) {
        if isUntracked {
            guard untrackedWatch == nil else { return }
            // The watch ends with the view as well as when cancelled.
            untrackedWatch = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: Self.untrackedPointerInterval)
                    guard let self, !Task.isCancelled else { return }
                    refreshPointerHover()
                }
            }
        } else if untrackedWatch != nil {
            stopWatchingUntracked()
            beginHoldRelease()
        }
    }

    private func stopWatchingUntracked() {
        untrackedWatch?.cancel()
        untrackedWatch = nil
    }

    private func isPointer(in rect: NSRect) -> Bool {
        guard let window, window.isKeyWindow, !isHiddenOrHasHiddenAncestor else { return false }
        let location = convert(window.convertPoint(fromScreen: pointerLocation()), from: nil)
        return rect.contains(location)
    }

    func schedulePointerRefresh() {
        // Attachment/layout may run inside SwiftUI's update. Read the settled
        // geometry on the next main-loop turn, without publishing during it.
        DispatchQueue.main.async { [weak self] in
            self?.refreshPointerHover()
        }
    }

    // MARK: - Actions - Holds

    @objc private func menuTrackingBegan(_ notification: Notification) {
        guard let menu = notification.object as? NSMenu,
            !trackingMenus.isEmpty || isPointerOnSurface
        else { return }
        trackingMenus.insert(ObjectIdentifier(menu))
        refreshPointerHover()
    }

    @objc private func menuTrackingEnded(_ notification: Notification) {
        guard let menu = notification.object as? NSMenu,
            trackingMenus.remove(ObjectIdentifier(menu)) != nil
        else { return }
        // This also covers Escape and selecting an action. Neither needs to
        // produce another mouse event to resolve the surface's visibility.
        beginHoldRelease()
    }

    /// Popovers are child windows that leave their parent key, so they are
    /// claimed as they open rather than when the keyboard moves. The window
    /// is not placed yet, so the keyboard stands in for where it came from.
    @objc private func popoverWillShow(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover,
            lastReportedHover == true,
            let window,
            let keyWindow = NSApp.keyWindow,
            keyWindow === window || isOpened(byThisWindow: keyWindow)
        else { return }
        heldPopovers.add(popover)
    }

    @objc private func popoverWillClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover, heldPopovers.contains(popover) else { return }
        heldPopovers.remove(popover)
        beginHoldRelease()
    }

    @objc private func anyWindowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, heldWindows.contains(closing) else { return }
        heldWindows.remove(closing)
        beginHoldRelease()
    }

    @objc private func windowResignedKey(_ notification: Notification) {
        // AppKit has already made the next window key. One this window opened —
        // an extension's popup, a sheet, a popover taking typing — belongs to
        // whatever in the surface opened it.
        if lastReportedHover == true, let keyWindow = NSApp.keyWindow, isOpened(byThisWindow: keyWindow) {
            heldWindows.add(keyWindow)
        }
        refreshPointerHover()
    }

    @objc private func windowBecameKey(_ notification: Notification) {
        // A popup that held the keyboard has been ordered out by now, even when
        // its close notification is still to come.
        refreshPointerHover()
    }

    private func isOpened(byThisWindow candidate: NSWindow) -> Bool {
        guard let window, candidate !== window else { return false }
        return sequence(first: candidate, next: { $0.parent ?? $0.sheetParent })
            .dropFirst()
            .contains { $0 === window }
    }

    private func releaseWindowsNoLongerShown() {
        let hidden = heldWindows.allObjects.filter { !$0.isVisible }
        guard !hidden.isEmpty else { return }
        hidden.forEach(heldWindows.remove)
        beginHoldRelease()
    }

    /// Holds a hover the pointer starts for as long as the surface it brought
    /// out takes to slide in, ``revealHold``.
    private func holdWhileRevealing() {
        revealRevision += 1
        let revision = revealRevision
        isRevealing = true
        let slide = revealHold
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: slide)
            guard let self, revealRevision == revision else { return }
            isRevealing = false
            refreshPointerHover()
        }
    }

    private func beginHoldRelease() {
        holdReleaseRevision += 1
        let revision = holdReleaseRevision
        isReleasingHold = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdReleaseDelay) { [weak self] in
            guard let self, self.holdReleaseRevision == revision else { return }
            self.isReleasingHold = false
            self.refreshPointerHover()
        }
    }

    // MARK: - Static Actions

    /// Whether `location` on screen lies out past the window `frame`'s
    /// `edge`.
    private static func isPast(_ edge: CGRectEdge, of frame: NSRect, at location: NSPoint) -> Bool {
        if edge == .minXEdge { return location.x < frame.minX }
        if edge == .maxXEdge { return location.x > frame.maxX }
        return edge == .minYEdge ? location.y < frame.minY : location.y > frame.maxY
    }

    // MARK: - Mutators

    /// Sets how much of the region along `edge` lies over the page beside the
    /// surface rather than over the surface itself.
    func setExitMargin(_ margin: CGFloat, on edge: CGRectEdge) {
        guard margin != exitMargin || edge != exitEdge else { return }
        exitMargin = margin
        exitEdge = edge
        updateTrackingAreas()
    }
}
