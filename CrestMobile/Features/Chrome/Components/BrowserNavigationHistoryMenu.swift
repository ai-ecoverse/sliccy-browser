import SwiftUI

/// The rows of one direction of a page's history, as the core lists them,
/// ending with the way to History.
///
/// Every iOS and iPadOS chrome that hangs history off a navigation control
/// uses it: the sidebar strip and the compact shell's floating history capsule.
/// macOS shows the same rows in an AppKit menu
/// (`BrowserNavigationHistoryMenuTriggerView`).
struct BrowserNavigationHistoryMenu: View {
    // MARK: - Variables

    let direction: BrowserSidebarNavigationControl
    let port: BrowserSidebarNavigationPort

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuRows(rows: port.historyMenu(direction.menu), space: { _ in nil }, choose: port.choose)
    }
}
