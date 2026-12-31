import UIKit

/// The software keyboard as the system last reported it.
///
/// A report that a keyboard shows does not say there is one: as a window
/// turns, the system reports one of no height, and never that it went. Where
/// the keyboard ends up says whether it takes room.
struct MobileSoftwareKeyboard: Equatable, Sendable {
    // MARK: - Static Variables

    static let hidden = MobileSoftwareKeyboard(endFrame: .null, screenBounds: .null, changedDisplays: false)

    /// A keyboard narrower than this much of the window floats over it.
    private static let floatingMaximumWidthRatio: CGFloat = 0.85

    // MARK: - Variables

    let endFrame: CGRect
    let screenBounds: CGRect
    /// Whether the window moved to a folding phone's other display since the
    /// keyboard came up. The system then keeps the first display's keyboard in
    /// the window's layout after it went, until the next one comes up.
    let changedDisplays: Bool

    /// Whether the keyboard covers part of the screen: not one of no height,
    /// one put away beside a hardware keyboard, or one left behind as the
    /// window turns or moves to the other display.
    var coversScreen: Bool {
        guard !endFrame.isEmpty else { return false }
        return screenBounds.isNull || endFrame.intersects(screenBounds)
    }

    /// Whether this is where the keyboard stood before the window turned: it is
    /// wider than the screen. The strip a page's field shows beside a hardware
    /// keyboard is reported this way, and never where it went.
    var predatesTurn: Bool {
        !screenBounds.isNull && !endFrame.isNull && endFrame.width > screenBounds.width
    }

    // MARK: - Initializers

    private init(endFrame: CGRect, screenBounds: CGRect, changedDisplays: Bool) {
        self.endFrame = endFrame
        self.screenBounds = screenBounds
        self.changedDisplays = changedDisplays
    }

    @MainActor
    init(notification: Notification) {
        // visionOS has no screen: its keyboard floats apart from the window
        // and covers none of it.
        #if os(visionOS)
            self = .hidden
        #else
            self.init(
                endFrame: notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .null,
                screenBounds: (notification.object as? UIScreen)?.bounds ?? .null,
                changedDisplays: false
            )
        #endif
    }

    // MARK: - Actions - Reports

    /// The keyboard as the system reports it next.
    func followed(by next: MobileSoftwareKeyboard) -> MobileSoftwareKeyboard {
        MobileSoftwareKeyboard(
            endFrame: next.endFrame,
            screenBounds: next.screenBounds,
            changedDisplays: coversScreen && (changedDisplays || !isOnDisplay(of: next))
        )
    }

    /// The keyboard once the system says it goes. A report from before a turn
    /// holds until the next one, as the system keeps its room in the page's
    /// layout until then. One that changed displays holds until it is gone,
    /// when the window clears the room it leaves.
    func gone() -> MobileSoftwareKeyboard {
        predatesTurn || changedDisplays ? self : .hidden
    }

    /// Whether `other` was reported for the same display, whichever way up.
    private func isOnDisplay(of other: MobileSoftwareKeyboard) -> Bool {
        guard !screenBounds.isNull, !other.screenBounds.isNull else { return true }
        let size = screenBounds.size
        let otherSize = other.screenBounds.size
        return size == otherSize || size == CGSize(width: otherSize.height, height: otherSize.width)
    }

    // MARK: - Actions - Traces

    /// Whether a keyboard that ends at `endFrame` is off the screen but for a
    /// trace: a sliver far thinner than a pixel, which rounding leaves as the
    /// system places the keyboard for a window that is not full screen.
    static func leavesTrace(_ endFrame: CGRect, on screenBounds: CGRect) -> Bool {
        let covered = endFrame.intersection(screenBounds)
        return !covered.isNull && covered.height > 0 && covered.height < 0.01
    }

    /// Reports a keyboard that left only a trace again, as one that is gone.
    /// WebKit takes the trace for a keyboard over the page, and still does at
    /// the same place once the window is taller: the page then moves what it
    /// fixes to its top out of sight as it scrolls. It hears this report after
    /// the one that `notification` is.
    @MainActor
    static func clearTrace(reportedBy notification: Notification) {
        // visionOS has no screen for a keyboard to leave a trace on.
        #if !os(visionOS)
            guard let screen = notification.object as? UIScreen, var report = notification.userInfo,
                let endFrame = report[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
                leavesTrace(endFrame, on: screen.bounds)
            else { return }
            report[UIResponder.keyboardFrameEndUserInfoKey] = CGRect(
                x: endFrame.minX, y: screen.bounds.maxY, width: endFrame.width, height: 0)
            let cleared = Notification(name: notification.name, object: screen, userInfo: report)
            Task { @MainActor in NotificationCenter.default.post(cleared) }
        #endif
    }

    // MARK: - Actions - Layout

    /// Whether a window of `size` makes room for the keyboard: not for one
    /// that covers nothing, that floats over the window, or that is no longer
    /// where it was reported.
    func takesRoom(inWindowOf size: CGSize) -> Bool {
        guard coversBottom(ofWindowOf: size), !predatesTurn else { return false }
        return size.width <= 0 || endFrame.width >= size.width * Self.floatingMaximumWidthRatio
    }

    /// Whether the keyboard covers the bottom of a window of `size`.
    func coversBottom(ofWindowOf size: CGSize) -> Bool {
        coversScreen && !endsAboveBottom(ofWindowOf: size)
    }

    /// Whether the system keeps room in a window of `size` for a keyboard that
    /// is no longer where it was reported, or that it reports with no height.
    func leavesRoomBehind(inWindowOf size: CGSize) -> Bool {
        guard !endFrame.isNull else { return false }
        return predatesTurn || endFrame.isEmpty || endsAboveBottom(ofWindowOf: size)
    }

    /// Whether the keyboard ends above the window's bottom. One at the bottom
    /// of the screen never does: this one floats, or it went as the iPad
    /// turned with the keyboard up for another window's field, where the
    /// system goes on reporting it.
    private func endsAboveBottom(ofWindowOf size: CGSize) -> Bool {
        endFrame.maxY < size.height
    }
}
