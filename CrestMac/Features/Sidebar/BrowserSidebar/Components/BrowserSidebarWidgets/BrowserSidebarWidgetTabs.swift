import Foundation

/// What a widget does with the tab it stands for, wherever the widget is
/// placed: shows the tab that plays, and gives its icon.
@MainActor
struct BrowserSidebarWidgetTabs {
    // MARK: - Variables

    let context: BrowserSidebarContext
    let pages: BrowserPagePool

    // MARK: - Actions - Cards

    /// The cards of `widgets` as this window shows them.
    func source(of widgets: BrowserSidebarWidgets?) -> BrowserSidebarWidgetSource {
        BrowserSidebarWidgetSource(widgets: widgets, showTab: activate, faviconData: faviconData)
    }

    // MARK: - Actions - Tabs

    /// Shows the tab `assignment` names in its Space, once the Space is
    /// unlocked.
    func activate(_ assignment: BrowserTabRuntimeAssignment) {
        Task { @MainActor in
            guard
                pages.containsResidentPage(matching: assignment),
                let space = context.browser.spaceModel(matching: assignment.spaceAssignment),
                space.shownTab(assignment.tabID) != nil,
                await context.spaceAccess.unlock(space)
            else { return }
            context.selectSpace(assignment.spaceID)
            context.browser.selectTab(assignment.tabID)
            pages.select()
        }
    }

    /// The icon of the tab `assignment` names, while its Space shows it.
    func faviconData(_ assignment: BrowserTabRuntimeAssignment) -> Data? {
        guard context.browser.spaceModel(matching: assignment.spaceAssignment)?.shownTab(assignment.tabID) != nil
        else { return nil }
        return context.browser.core.state.favicons.image(of: assignment.tabID)
    }
}
