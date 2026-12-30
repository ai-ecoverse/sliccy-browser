import Foundation

/// One row the person chose from a sidebar menu, run by the core. The window
/// then does what only the menu can of what the core asks of the platform.
@MainActor
struct BrowserSidebarMenuTurn {
    // MARK: - Variables

    let host: BrowserSidebarMenuHost
    let choice: MenuChoice

    var context: BrowserSidebarListContext { host.context }
    var browser: BrowserStore { context.browser }

    // MARK: - Actions - Running

    /// Sends the choice, and performs what the core asks of the menu.
    func run() {
        let requested = browser.choose(
            choice, matching: host.assignment, direction: host.direction, surface: host.surface)
        for action in requested { action.perform(on: self) }
    }

    // MARK: - Actions - Selection

    /// Adds `item` to the window's selection, or starts picking with it where
    /// the sidebar picks by tapping.
    func addToSelection(_ item: BrowserSelectionItemID) {
        if host.picksByTapping {
            BrowserSidebarPicks.begin(with: item, in: browser)
        } else {
            browser.tabMultiSelection.add(item, units: BrowserSidebarSelection.itemUnits(in: browser))
        }
    }
}
