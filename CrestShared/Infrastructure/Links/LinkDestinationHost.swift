import Foundation

/// Context-menu destinations use the same tab-opening and access rules as the sidebar.
@MainActor
struct BrowserLinkDestinationHost {
    // MARK: - Static Variables

    static let unavailable = BrowserLinkDestinationHost()

    // MARK: - Variables

    weak var browser: BrowserStore?
    weak var spaceAccess: BrowserSpaceAccessController?

    // MARK: - Actions - Link Destinations

    /// Whether the Space `spaceID` names is one of this window's, not being
    /// deleted and unlocked, so a page in it may act for the person.
    func showsUnlockedSpace(_ spaceID: UUID) -> Bool {
        guard let browser, let spaceAccess, !browser.isDeleting(spaceID), let space = browser.spaceModel(spaceID)
        else { return false }
        return !spaceAccess.isLocked(space)
    }

    func canOpenLink(from source: BrowserTabRuntimeAssignment) -> Bool {
        guard let browser, let spaceAccess,
            let space = browser.selectedUnlockedSpace(
                matching: BrowserSpaceRuntimeAssignment(
                    spaceID: source.spaceID, profileID: source.profileID
                ), accessController: spaceAccess)
        else { return false }
        return space.shownTab(source.tabID) != nil
    }

    func otherSpaces(from source: BrowserTabRuntimeAssignment) -> [SpaceModel] {
        guard canOpenLink(from: source), let browser, let spaceAccess else { return [] }
        return browser.availableTabMoveDestinationSpaces(
            from: BrowserSpaceRuntimeAssignment(
                spaceID: source.spaceID, profileID: source.profileID
            ), accessController: spaceAccess)
    }

    /// The other Spaces a link from `source` opens in, split where one group
    /// ends and the next begins, as menus that list Spaces separate them.
    func otherSpaceGroups(from source: BrowserTabRuntimeAssignment) -> [[SpaceModel]] {
        browser?.grouped(otherSpaces(from: source)) ?? []
    }

    func selectionSearch(
        for text: String,
        from source: BrowserTabRuntimeAssignment
    ) -> BrowserSelectionSearchDestination? {
        guard canOpenLink(from: source), let browser,
            let search = try? browser.core.query(
                SelectionSearch(workspaceID: browser.family.workspaceID, spaceID: source.spaceID, text: text)),
            let url = search.url.flatMap(URL.init(string:))
        else { return nil }
        return BrowserSelectionSearchDestination(url: url, engineTitle: search.engineTitle)
    }

    /// Opens `url`, picked from the menu of the page in `source`, in a shown tab
    /// of `destination`, which the core places where links open.
    /// Only a tab in the page's own Space names the page as its source.
    @discardableResult
    func openLink(
        _ url: URL,
        from source: BrowserTabRuntimeAssignment,
        in destination: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard ExternalWebLink.accepts(url),
            canOpenLink(from: source), let browser, let spaceAccess,
            browser.unlockedSpace(matching: destination, accessController: spaceAccess) != nil
        else { return false }
        return browser.openSessionTab(
            .page(url), in: destination.spaceID,
            insertingAfter: destination.spaceID == source.spaceID ? source.tabID : nil, opening: .link) != nil
    }
}

struct BrowserSelectionSearchDestination: Equatable, Sendable {
    let url: URL
    /// The name of the engine that runs the search.
    let engineTitle: String
}
