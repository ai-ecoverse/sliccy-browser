import SwiftUI

/// The empty area of a Space's sidebar: it moves the window where the shell
/// lets it, and its context menu is the core's.
struct BrowserSidebarBackgroundInteractionView: View {
    // MARK: - Variables

    let browser: BrowserStore
    let assignment: BrowserSpaceRuntimeAssignment
    let chromeActions: BrowserSidebarChromeActions

    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.browserLayoutSpaceParts) private var layoutParts

    /// The Space manager's cards stand in no layout to customize.
    private var surface: SidebarMenuSurface {
        SidebarMenuSurface(
            selectsItems: true, picksByTapping: capabilities.picksByTapping, opensTabs: capabilities.opensNewTabs,
            customizesLayout: layoutParts != nil)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        // Dragging the empty sidebar moves the window, where the shell lets
        // it. Its double-click opens a new tab
        // (`BrowserSidebarEmptySpaceNewTabGesture`) rather than acting as the
        // title bar, as it has since Crest offered it.
        Color.clear
            .contentShape(.rect)
            .gesture(WindowDragGesture(), isEnabled: capabilities.movesWindowFromEmptySpace)
            .allowsWindowActivationEvents()
            .contextMenu {
                CoreMenuContent(browser: browser, assignment: assignment, surface: surface, follow: follow) { context in
                    SidebarBackgroundMenu(
                        workspaceID: browser.family.workspaceID, spaceID: assignment.spaceID, context: context,
                        surface: surface)
                }
            }
            .accessibilityLabel("Sidebar background")
            .accessibilityHint(
                capabilities.movesWindowFromEmptySpace
                    ? "Drag to move the window or open Space actions" : "Open Space actions")
    }

    // MARK: - Actions - Following

    /// Opens a Space's settings where this sidebar shows them.
    private func follow(_ action: PlatformAction) {
        switch action {
        case .beginSpaceRename(let made):
            guard let space = browser.spaceModel(made.spaceID) else { return }
            chromeActions.presentNewSpace?(BrowserSpaceRuntimeAssignment(space: space))
        case .openSpaceAppearance(let asked):
            guard let space = browser.spaceModel(asked.spaceID) else { return }
            chromeActions.presentSpaceSettings(BrowserSpaceRuntimeAssignment(space: space))
        default: break
        }
    }
}
