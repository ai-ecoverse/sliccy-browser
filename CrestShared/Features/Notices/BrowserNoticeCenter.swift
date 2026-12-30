import Foundation

/// Delivers notices to the window the person is looking at, for callers that
/// do not hold a window's notices: engine toasts, extension actions, page
/// services, Settings. The window registered most recently stands in when
/// none is focused.
@MainActor
final class BrowserNoticeCenter {
    // MARK: - Static Variables

    static let shared = BrowserNoticeCenter()

    // MARK: - Types

    private struct Receiver {
        weak var notices: BrowserNotices?
        /// The core window these notices belong to, or nil for one that is no
        /// core window of its own, such as a Quick Window.
        let windowID: UUID?
        let isFocused: @MainActor () -> Bool
    }

    // MARK: - Variables

    private var receivers: [Receiver] = []
    /// What the core said while no window could show it, such as while the first
    /// window opened. The next window to show says it.
    private var waiting: [BrowserNotice] = []

    // MARK: - Actions - Receivers

    /// Lets a window's `notices` show what callers post while `isFocused`
    /// holds, and what callers acting for the core window `windowID` post
    /// while several windows are focused. Registering again makes the window
    /// the one that stands in.
    func register(
        _ notices: BrowserNotices, windowID: UUID? = nil, isFocused: @escaping @MainActor () -> Bool
    ) {
        receivers.removeAll { $0.notices == nil || $0.notices === notices }
        receivers.append(Receiver(notices: notices, windowID: windowID, isFocused: isFocused))
    }

    /// A window that registered its notices is on screen, so it says what
    /// waited for one.
    func windowDidShow() {
        let notices = waiting
        waiting = []
        for notice in notices { post(notice) }
    }

    // MARK: - Actions - Posting

    /// Shows `notice` in the window the person is looking at, or in the next
    /// one that shows while there is none.
    func postOnceShown(_ notice: BrowserNotice) {
        if post(notice) == nil { waiting.append(notice) }
    }

    /// Shows `notice` in the window the person is looking at, and answers
    /// that window's notices, which can put it away early.
    @discardableResult
    func post(_ notice: BrowserNotice) -> BrowserNotices? {
        receivers.removeAll { $0.notices == nil }
        let target = (receivers.last(where: { $0.isFocused() }) ?? receivers.last)?.notices
        target?.show(notice)
        return target
    }

    /// Shows `notice` for a caller acting for the core window `windowID`: in
    /// that window while it is focused, as each active iPad scene is, and
    /// otherwise in the window the person is looking at, such as the Quick
    /// Window a palette of that window opened in.
    @discardableResult
    func post(_ notice: BrowserNotice, for windowID: UUID) -> BrowserNotices? {
        receivers.removeAll { $0.notices == nil }
        guard let own = receivers.last(where: { $0.windowID == windowID && $0.isFocused() })?.notices else {
            return post(notice)
        }
        own.show(notice)
        return own
    }
}
