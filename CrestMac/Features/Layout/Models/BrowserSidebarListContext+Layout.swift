import SwiftUI

extension BrowserSidebarListContext {
    // MARK: - Actions - Making

    /// `space` and `window` as the read model keeps them, and what a piece of
    /// the layout acts on their tabs through, as the sidebar's rows do, with
    /// `interaction` the drag it shares.
    @MainActor static func layout(
        of space: SpaceModel, window: WindowStateModel, in model: BrowserRootModel,
        interaction: BrowserSidebarInteractionState
    ) -> BrowserSidebarListContext {
        let browser = model.browser
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        return BrowserSidebarListContext(
            space: space, window: window, favicons: browser.core.state.favicons, browser: browser,
            spaceAccess: model.spaceAccess,
            pageAccess: BrowserSidebarPageAccess(pages: model.pages, spaceAccess: model.spaceAccess),
            tabActions: BrowserSidebarTabActions(
                assignment: assignment, browser: browser,
                reorderState: interaction.sidebarReorderState, pages: model.pages,
                spaceAccess: model.spaceAccess),
            capabilities: BrowserInteractionCapabilities(),
            select: { [model] tabID in
                browser.tabMultiSelection.click(.tab(tabID), units: BrowserSidebarSelection.itemUnits(in: browser))
                browser.selectTab(tabID)
                model.pages.select()
            },
            restoreSavedLocation: { [model] tabID in
                BrowserSavedLocationRestoreAction(
                    browser: browser, pages: model.pages, spaceAccess: model.spaceAccess,
                    show: { assignment in
                        browser.selectTab(assignment.tabID)
                        model.pages.select()
                        return model.pages.activePage(matching: assignment)
                    }
                ).perform(BrowserTabRuntimeAssignment(tabID: tabID, spaceID: space.id, profileID: space.profileID))
            })
    }
}
