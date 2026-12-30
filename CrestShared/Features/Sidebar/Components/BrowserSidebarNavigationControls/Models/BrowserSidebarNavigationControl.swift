import Foundation

/// One direction of page history in the sidebar strip: its chevron, its
/// labels, and the port calls that ask about and walk that direction. The
/// history control reads them instead of switching over directions.
struct BrowserSidebarNavigationControl: Hashable, Sendable {
    // MARK: - Variables

    static let back = BrowserSidebarNavigationControl(
        name: "back", systemImage: "chevron.backward", accessibilityLabel: "Back",
        accessibilityIdentifier: "browser-back-control", command: .back, menu: .back,
        isAvailable: { $0.canGoBack() })
    static let forward = BrowserSidebarNavigationControl(
        name: "forward", systemImage: "chevron.forward", accessibilityLabel: "Forward",
        accessibilityIdentifier: "browser-forward-control", command: .forward, menu: .forward,
        isAvailable: { $0.canGoForward() })

    let name: String
    let systemImage: String
    let accessibilityLabel: LocalizedStringResource
    let accessibilityIdentifier: String

    /// The command that walks this direction, whose name and keys the tooltip
    /// shows.
    let command: BrowserCommand

    /// Which of the core's history menus lists the pages in this direction.
    let menu: HistoryMenuDirection

    /// Whether there is anywhere to go in this direction.
    let isAvailable: @MainActor @Sendable (BrowserSidebarNavigationPort) -> Bool

    // MARK: - Actions - Navigation

    /// Walks one page in this direction.
    @MainActor
    func navigate(_ port: BrowserSidebarNavigationPort) {
        port.perform(command)
    }

    // MARK: - Actions - Identity

    static func == (lhs: BrowserSidebarNavigationControl, rhs: BrowserSidebarNavigationControl) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
