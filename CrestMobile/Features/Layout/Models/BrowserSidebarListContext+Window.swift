import SwiftUI

extension BrowserSidebarListContext {
    // MARK: - Initializers

    /// The lists of `space` as a touch window shows them, down its sidebar or
    /// in a bar: every section anchors its rows' pages in one namespace, and
    /// `selectTab` takes the window to a tab. Nil until the core has said what
    /// the window shows.
    @MainActor
    init?(
        of space: SpaceModel, browser: BrowserStore, pages: MobileBrowserPageStore,
        spaceAccess: BrowserSpaceAccessController, capabilities: BrowserInteractionCapabilities,
        reorderState: BrowserSidebarReorderState, promotionNamespace: Namespace.ID,
        selectTab: @escaping (UUID) -> Void
    ) {
        guard let window = browser.windowModel else { return nil }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        self.init(
            space: space, window: window, favicons: browser.core.state.favicons, browser: browser,
            spaceAccess: spaceAccess,
            pageAccess: BrowserSidebarPageAccess(pages: pages),
            tabActions: BrowserSidebarTabActions(
                assignment: assignment, browser: browser, reorderState: reorderState, pages: pages,
                spaceAccess: spaceAccess),
            capabilities: capabilities,
            promotionNamespaces: [
                .pinned: promotionNamespace, .saved: promotionNamespace, .current: promotionNamespace,
            ],
            select: selectTab,
            restoreSavedLocation: { tabID in
                guard browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil
                else { return }
                BrowserSavedLocationRestoreAction(
                    browser: browser, pages: pages, spaceAccess: spaceAccess,
                    show: { shown in
                        selectTab(shown.tabID)
                        return MobileSelectedPageActionPort(
                            browser: browser, pages: pages, spaceAccess: spaceAccess, expectedAssignment: shown
                        ).activePage
                    }
                ).perform(
                    BrowserTabRuntimeAssignment(
                        tabID: tabID, spaceID: assignment.spaceID, profileID: assignment.profileID))
            })
    }
}
