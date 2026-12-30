import SwiftUI

extension MobileBrowserRootModel {
    // MARK: - Actions - Performing

    /// Has the window do what the core asks of it, from the first time it
    /// shows, since SwiftUI makes models it never keeps.
    func takeRequests() {
        guard !takesRequests else { return }
        takesRequests = true
        performer.follow()
    }

    /// Lets go of the window's views, which hold this model.
    func leaveCommands() {
        performer.leave()
        commandReadings.forget()
    }

    // MARK: - Actions - Opening

    /// Opens `url` as a new tab in the Space `spaceID`, unlocking the Space
    /// first, and shows it there.
    func openPage(_ url: URL?, inSpace spaceID: UUID) {
        guard let url, ExternalWebLink.accepts(url), let space = browser.spaceModel(spaceID) else { return }
        Task {
            guard await spaceAccess.unlock(space) else { return }
            guard browser.openNewTab(url: url, matching: BrowserSpaceRuntimeAssignment(space: space)) != nil else {
                return
            }
            pages.selectAndNavigate(to: url.absoluteString)
            navigation.selectTab()
        }
    }

    /// Shows the Space a person picked away from the sidebar's pager.
    func selectSpace(_ spaceID: UUID, beforeSynchronization: () -> Void) {
        browser.selectSpace(spaceID)
        guard browser.selectedSpaceID == spaceID else { return }
        synchronizePages()
        beforeSynchronization()
        showSelectedSpace()
    }
}

// MARK: - Following a command

extension MobileBrowserRootModel {
    /// Hosts the pages the window's tabs show now.
    func synchronizePages() {
        pages.reconcile()
        pages.select()
    }

    /// Puts the shown tab's address in the address field.
    func synchronizeAddress() {
        address = browser.shownTab?.url ?? ""
    }

    /// Shows the shown tab's page, or the tab viewer when no tab is shown.
    func showSelectedTab() {
        synchronizeAddress()
        if browser.shownTab == nil {
            navigation.showTabViewer()
        } else {
            navigation.selectTab()
        }
    }

    /// Shows what the window shows in its Space, the Start Page included.
    func showSelectedSpace() {
        synchronizeAddress()
        navigation.selectTab()
    }
}
