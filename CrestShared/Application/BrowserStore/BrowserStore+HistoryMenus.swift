import Foundation

/// The menus of a page's back and forward controls, which the core lays out.
extension BrowserStore {
    // MARK: - Actions - Reading

    /// The menu of the pages `direction` of `page`, or of no page, in the
    /// browser window `windowID`, or outside any.
    func historyMenu(
        _ direction: HistoryMenuDirection, of page: BrowserPlatformPage?, in windowID: UUID?
    ) -> [MenuRow] {
        let menu = NavigationHistoryMenu(windowID: windowID, pageID: page?.corePage.id, direction: direction)
        return (try? core.query(menu).rows) ?? []
    }

    // MARK: - Actions - Choosing

    /// Takes the page `entry` belongs to there.
    func goToHistoryEntry(_ entry: HistoryEntryChoice, in windowID: UUID?) {
        core.choose(.historyEntryChoice(entry), in: windowID)
    }
}
