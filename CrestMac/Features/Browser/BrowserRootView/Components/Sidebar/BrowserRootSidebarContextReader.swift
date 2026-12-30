import SwiftUI

/// Hands its content the window's sidebar context: what the shell can do,
/// the sidebar's ports bound to the window's card pool, and what opens a
/// Space's settings beside its card in the Space manager. Every side and
/// bar of the layout reads the window through one.
struct BrowserRootSidebarContextReader<Content: View>: View {
    // MARK: - Variables

    let model: BrowserRootModel
    @ViewBuilder let content: (BrowserSidebarContext) -> Content

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserSidebar(
            browser: model.browser,
            pageAccess: pageAccess,
            spaceAccess: model.spaceAccess,
            capabilities: capabilities,
            utilityCoordinator: utilityCoordinator,
            utilityPresentation: model.chrome.utilityPresentation,
            chromeActions: chromeActions,
            content: content
        )
    }

    /// What this shell can do: a pointer rests over the chrome, nothing is aimed
    /// at with a finger, and the window never zooms a page in.
    private var capabilities: BrowserInteractionCapabilities {
        BrowserInteractionCapabilities()
    }

    private var pageAccess: BrowserSidebarPageAccess {
        BrowserSidebarPageAccess(pages: model.pages, spaceAccess: model.spaceAccess)
    }

    private var utilityCoordinator: BrowserSidebarUtilityCoordinator {
        BrowserSidebarUtilityCoordinator(
            browser: model.browser,
            pages: model.pages,
            spaceAccess: model.spaceAccess,
            showsUtilityPane: { [model] in model.showsUtilityPane(in: model.layoutPlan) }
        )
    }

    private var chromeActions: BrowserSidebarChromeActions {
        BrowserSidebarChromeActions(
            presentSpaceSettings: { presentSpaceSettings(for: $0) },
            presentNewSpace: {
                model.pages.select()
                presentSpaceSettings(for: $0, intent: .newSpace)
            }
        )
    }

    /// Opens the Space manager over the window with the Space's settings
    /// beside its card.
    private func presentSpaceSettings(
        for assignment: BrowserSpaceRuntimeAssignment,
        intent: BrowserSettingsSpaceIntent = .none
    ) {
        model.spaceManager.edit(assignment.spaceID, intent: intent)
        model.browser.presentSpaceManager(true)
    }
}
