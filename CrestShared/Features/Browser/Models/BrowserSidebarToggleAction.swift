import Foundation

/// What the sidebar's toggle does from where the sidebar is.
struct BrowserSidebarToggleAction: Hashable, Sendable {
    // MARK: - Static Variables

    static let hide = BrowserSidebarToggleAction(name: "hide", title: "Hide Sidebar")
    static let dock = BrowserSidebarToggleAction(name: "dock", title: "Dock Sidebar")
    static let undock = BrowserSidebarToggleAction(name: "undock", title: "Undock Sidebar")
    static let show = BrowserSidebarToggleAction(name: "show", title: "Show Sidebar")

    // MARK: - Variables

    let name: String
    let title: LocalizedStringResource

    // MARK: - Initializers

    private init(name: String, title: LocalizedStringResource) {
        self.name = name
        self.title = title
    }

    // MARK: - Actions - Identity

    static func == (lhs: BrowserSidebarToggleAction, rhs: BrowserSidebarToggleAction) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
