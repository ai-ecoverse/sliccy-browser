import Foundation

/// What a window scene on iPhone and iPad shows when a shortcut asks: the
/// tab and Space in front of the person's own browsing, the tabs it opens
/// and closes, and the Quick Windows and Peeks it presents. The scene's view
/// hands it the switch between the person's own browsing and private
/// browsing, which only the view holds.
extension MobileBrowserWindowSceneModel {
    // MARK: - Types

    /// How the scene's view moves between the person's own browsing and
    /// private browsing.
    struct AutomationModes {
        /// Whether the scene shows private browsing now.
        let showsPrivate: @MainActor () -> Bool
        /// Shows the person's own browsing.
        let showPersistent: @MainActor () -> Void
        /// Shows private browsing, at `url` when one is given.
        let openPrivate: @MainActor (URL?) -> Void
    }

    // MARK: - Variables

    /// The Space and tab the scene shows of the person's own browsing, or nil
    /// while it shows private browsing.
    var automationShownSpaceID: UUID? {
        automationModes?.showsPrivate() == true ? nil : browser.shownSpace?.id
    }

    var automationShownTabID: UUID? {
        automationModes?.showsPrivate() == true ? nil : browser.shownTab?.id
    }

    // MARK: - Actions - Tabs

    /// Opens `url` as a new tab of Space `spaceID`, shown in the scene when
    /// `shows`, and answers the tab.
    func automationOpenTab(_ url: URL, in spaceID: UUID, shows: Bool) -> UUID? {
        guard shows else { return browser.openBackgroundTab(url: url, in: spaceID) }
        automationModes?.showPersistent()
        browser.selectSpace(spaceID)
        guard let tabID = browser.openNewTab(url: url, in: spaceID, selecting: true) else { return nil }
        pages.select()
        navigation.selectTab()
        return tabID
    }

    /// Shows tab `tabID` of Space `spaceID` in the scene.
    func automationShowTab(_ tabID: UUID, in spaceID: UUID) -> Bool {
        automationModes?.showPersistent()
        browser.selectSpace(spaceID)
        guard browser.activateSessionTab(tabID, in: spaceID) else { return false }
        pages.select()
        navigation.selectTab()
        return true
    }

    /// Closes tab `tabID` of Space `spaceID`, and answers whether it closed,
    /// waiting a moment for a page asked whether it may go.
    func automationCloseTab(_ tabID: UUID, in spaceID: UUID) async -> Bool {
        if browser.closeTab(tabID, in: spaceID) { return true }
        let deadline = ContinuousClock.now + .seconds(2)
        while browser.spaceModel(spaceID)?.tabs.contains(tabID) == true, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return browser.spaceModel(spaceID)?.tabs.contains(tabID) != true
    }

    /// Shows Space `spaceID` in the scene.
    func automationShowSpace(_ spaceID: UUID) -> Bool {
        guard browser.spaceModel(spaceID) != nil else { return false }
        automationModes?.showPersistent()
        browser.selectSpace(spaceID)
        pages.select()
        return true
    }

    // MARK: - Actions - Transient windows

    /// Shows private browsing, at `url` when one is given.
    func automationOpenPrivate(at url: URL?) -> Bool {
        guard let automationModes else { return false }
        automationModes.openPrivate(url)
        return true
    }

    /// Presents `url` in a Quick Window of Space `spaceID`.
    func automationOpenQuickWindow(_ url: URL, in spaceID: UUID) -> Bool {
        guard let space = browser.spaceModel(spaceID) else { return false }
        automationModes?.showPersistent()
        transientBrowsing.presentQuickWindow(
            BrowserQuickWindowRequest(url: url, spaceAssignment: BrowserSpaceRuntimeAssignment(space: space)))
        return true
    }

    /// Presents `url` in Peek over tab `tabID` of Space `spaceID`, which the
    /// scene shows.
    func automationOpenPeek(_ url: URL, over tabID: UUID, in spaceID: UUID) -> Bool {
        guard automationShownTabID == tabID, let space = browser.spaceModel(spaceID), let tab = space.shownTab(tabID)
        else { return false }
        transientBrowsing.presentPeek(
            BrowserPeekRequest(
                url: url, sourceTabID: tabID, sourceTitle: tab.title,
                spaceAssignment: BrowserSpaceRuntimeAssignment(space: space), trigger: .shortcut))
        return true
    }
}
