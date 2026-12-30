import Foundation

/// Keeps a Quick Window's or Peek's page as a tab. The core checks both Spaces
/// and whether the tab may take the live page; the adapter moves it when this
/// platform can.
struct BrowserTransientPagePromotion {
    // MARK: - Types

    enum Outcome {
        case adoptedLivePage
        case openedNewPage
        case selectedSpace
    }

    struct PromotedPage {
        let outcome: Outcome
        /// Nil when there was no address to keep and only the Space was shown.
        let tabID: UUID?
    }

    // MARK: - Variables

    /// The transient page, or nil when there is none to keep.
    let page: CorePage?
    /// Where the page is, or nil when it has not been anywhere worth keeping.
    let url: URL?
    let destinationAssignment: BrowserSpaceRuntimeAssignment
    /// Whether the window shows the new tab, or keeps it behind the one it shows.
    var shows = true
    /// Whether this platform can move the live page into the tab's window.
    var supportsLiveAdoption = true

    // MARK: - Actions - Promotion

    /// Keeps the page, or with no address to keep only shows the destination
    /// Space. `adoptPage` moves the live page into the new tab.
    @MainActor
    func perform(
        in browser: BrowserStore,
        isLocked: @MainActor (SpaceModel) -> Bool,
        adoptPage: (UUID, SpaceModel) -> Bool
    ) -> PromotedPage? {
        guard let destination = browser.spaceModel(matching: destinationAssignment) else { return nil }
        guard url != nil else {
            guard !isLocked(destination) else { return nil }
            browser.selectSpace(destination.id)
            return PromotedPage(outcome: .selectedSpace, tabID: nil)
        }
        guard let page, let promoted = browser.promoteTransientPage(page, into: destination.id, shows: shows),
            let currentDestination = browser.spaceModel(matching: destinationAssignment)
        else { return nil }
        let adoptedLivePage =
            supportsLiveAdoption && promoted.adoptsPage
            && adoptPage(promoted.tabID, currentDestination)
        return PromotedPage(outcome: adoptedLivePage ? .adoptedLivePage : .openedNewPage, tabID: promoted.tabID)
    }
}
