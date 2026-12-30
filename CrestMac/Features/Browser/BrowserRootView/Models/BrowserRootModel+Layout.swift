import SwiftUI

// MARK: - Layout

extension BrowserRootModel {
    /// The window's chrome as its layout gives it, the person's own or the
    /// one their settings describe, measured by the core.
    var layoutPlan: BrowserLayoutPlan {
        plans.measured(browser.core.state.deviceLayout, by: browser.core)
    }

    /// The window's chrome as it shows now: what hides with the sidebar, or
    /// for the page only, hidden, and its bars' rows as the core places them
    /// for the window's size. Every piece of the window's chrome comes from
    /// it.
    var windowPlan: BrowserLayoutPlan {
        plans.placed(browser.core.state.deviceLayout, in: windowFacts, by: browser.core)
    }

    /// What the core places the window's layout by: its size, how its
    /// sidebar shows, and how its pieces draw. Nil until the window has a
    /// size.
    private var windowFacts: WindowFacts? {
        let size = chrome.windowSize
        guard size.width > 0, size.height > 0 else { return nil }
        return WindowFacts(
            width: size.width, height: size.height, sidebarWidth: sidebarWidth,
            sidebarShown: chrome.columnVisibility != .detailOnly,
            sidebarDocked: sidebarPresentation.reservesSidebarWidth, pageOnly: chrome.showsPageOnly,
            columnGap: BrowserLayoutGrid.spacedGap,
            drawing: BrowserLayoutPlan.drawingFacts(spaceCount: browser.availableSpaces.count),
            // The window's buttons are a piece of the layout here, so nothing
            // makes room for them that full screen would give back.
            isFullScreen: false)
    }

    /// Whether the sidebar stands docked beside the page, so the page draws
    /// no frame of its own along that edge. A layout without a side holds
    /// no sidebar there, and the page keeps its frame all round.
    var sidebarDocksBesidePage: Bool {
        layoutPlan.primary != nil && sidebarPresentation.reservesSidebarWidth
    }

    /// Whether the window shows the pane Library and Downloads open in: the
    /// sidebar's Space pager, while `plan` mounts it and keeps it on show, or
    /// the Library's own sidebar, where it mounts no pager.
    func showsUtilityPane(in plan: BrowserLayoutPlan) -> Bool {
        plan.libraryStandsAlone || sidebarPresentation != .collapsed
    }

    /// Tells the core the sizes the window's layout has now, at the width its
    /// sidebar settled at, which decide how many pinned tabs fit. The core
    /// follows a changed layout itself.
    func reportRoom() {
        _ = try? browser.core.send(
            ReportWindowRoom(
                windowID: browser.windowID, facts: .current(sidebarWidth: sidebarWidthTransaction.persistedWidth)))
    }
}
