import Foundation

/// What the Space's header says and does while its rows are picked in a mode
/// of their own.
struct BrowserSpaceHeaderPicking {
    // MARK: - Variables

    /// How much is picked, as the core counts it. Asked as the header draws it,
    /// so a pick redraws the header alone.
    let picks: () -> SelectionBarAnswer?
    /// Whether every open tab is picked, so All lets go of them.
    let allArePicked: () -> Bool
    /// Picks every open tab, or lets go of every pick.
    let toggleAll: () -> Void
    /// Ends the mode.
    let done: () -> Void
}
