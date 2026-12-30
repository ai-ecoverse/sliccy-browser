import Foundation

/// Everything the sidebar's navigation controls need from the page layer, and
/// nothing else.
///
/// The two shells reach different things — one drives a pool of windowed pages
/// through a session, the other a single compact page through its selected-page port
/// — but the back, forward, and reload controls only ever ask the same few
/// questions. Those live here as closures rather than behind a protocol, for the
/// same reason `BrowserSidebarPageAccess` does: there is no third implementation
/// to swap in, only two concrete surfaces each shell binds in its own
/// convenience initializer.
///
/// Every closure reads through its surface at call time rather than capturing a
/// snapshot, so Observation still tracks what the controls touched — the
/// disabled states in particular are read inside a view body and have to
/// invalidate when the page's history changes.
///
/// None of the closures carries an isolation annotation, exactly like
/// `BrowserSidebarUtilityPlatformActions`: annotating them `@MainActor` would
/// also make them `@Sendable`, which the plain function values a View hands over
/// are not. The struct itself is isolated instead.
@MainActor
struct BrowserSidebarNavigationPort {
    /// Whether there is anywhere to go back to.
    let canGoBack: () -> Bool

    /// Whether there is anywhere to go forward to.
    let canGoForward: () -> Bool

    /// The core's menu of the pages one way from the current one.
    let historyMenu: (HistoryMenuDirection) -> [MenuRow]

    /// Runs a command on the page, as its keys and the menu bar do.
    let perform: (BrowserCommand) -> Void

    /// Goes to the page a history menu's row names.
    let goToHistoryEntry: (HistoryEntryChoice) -> Void

    /// Opens History, which keeps every visit the history menus leave out.
    let showHistory: () -> Void

    /// Whether the current page is still loading, which is what turns the
    /// reload control into a stop control.
    let isLoading: () -> Bool

    /// Whether there is a page to act on at all. Everything but the history
    /// menus is disabled while there is not.
    let hasActivePage: () -> Bool

    /// What the current page is showing, read only to decide whether the
    /// developer reload menu belongs beside the reload control.
    let activeURL: () -> URL?

    /// Clears the site's cookies and storage, reloads it, and says how it went.
    let clearCookiesAndReload: () async -> Void

    // MARK: - Actions - History

    /// Does what a history menu's row says: goes to its page, or opens
    /// History, where this place shows it.
    func choose(_ choice: MenuChoice) {
        if case .historyEntryChoice(let entry) = choice { goToHistoryEntry(entry) } else { showHistory() }
    }
}
