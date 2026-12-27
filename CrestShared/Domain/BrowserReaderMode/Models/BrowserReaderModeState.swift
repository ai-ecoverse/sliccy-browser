import Foundation

/// Where a page stands with Reader, from unprobed to showing.
struct BrowserReaderModeState: Hashable, Sendable {
    // MARK: - Static Variables

    static let unavailable = BrowserReaderModeState(name: "unavailable", canToggle: false, isActive: false)
    static let checking = BrowserReaderModeState(name: "checking", canToggle: false, isActive: false)
    static let available = BrowserReaderModeState(name: "available", canToggle: true, isActive: false)
    static let activating = BrowserReaderModeState(name: "activating", canToggle: false, isActive: false)
    static let active = BrowserReaderModeState(name: "active", canToggle: true, isActive: true)

    // MARK: - Variables

    let name: String

    /// Whether the Reader command can act now.
    let canToggle: Bool

    let isActive: Bool

    /// The Reader command's name, which turns Reader off while it shows.
    var actionTitle: LocalizedStringResource { isActive ? "Hide Reader" : "Show Reader" }

    // MARK: - Initializers

    private init(name: String, canToggle: Bool, isActive: Bool) {
        self.name = name
        self.canToggle = canToggle
        self.isActive = isActive
    }

    // MARK: - Actions - Identity

    static func == (lhs: BrowserReaderModeState, rhs: BrowserReaderModeState) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
