import SwiftUI

/// The windowed shell's sidebar adapter: it resolves what this shell can do,
/// binds the sidebar's ports to the window's card pool, and opens a Space's
/// settings beside its card in the Space manager.
struct BrowserRootSidebarContent: View {
    // MARK: - Variables

    let model: BrowserRootModel
    let commandSurfaceNamespace: Namespace.ID
    let tabPromotionNamespace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserSidebarStagedPresentation) private var stagedPresentation

    // MARK: - Actions - Presentation

    var body: some View {
        let presentation = stagedPresentation ?? model.sidebarPresentation
        BrowserSidebar(
            browser: model.browser,
            pageAccess: pageAccess,
            spaceAccess: model.spaceAccess,
            capabilities: capabilities,
            utilityCoordinator: utilityCoordinator,
            utilityPresentation: model.chrome.utilityPresentation,
            chromeActions: chromeActions
        ) { context in
            BrowserSidebarLoadedContent(
                context: context,
                pages: model.pages,
                address: model.addressBinding,
                isAddressEditing: model.isAddressEditingBinding,
                addressSpaceID: { model.addressSpaceID },
                addressFocusRequest: model.chrome.addressFocusRequest,
                activateAddress: { model.chrome.openLocation(model.address) },
                submitAddress: model.submitAddress,
                openNewTab: model.openNewTab,
                sidebarToggleAction: presentation.sidebarToggleAction,
                toggleSidebar: {
                    model.toggleSidebar(reduceMotion: reduceMotion)
                },
                commandSurfaceNamespace: commandSurfaceNamespace,
                commandPaletteHandoff: model.commandPaletteHandoff(reduceMotion: reduceMotion),
                tabPromotionNamespace: tabPromotionNamespace,
                isDocked: presentation.reservesSidebarWidth
            )
        }
    }

    /// What this shell can do: a pointer rests over the chrome, nothing is aimed
    /// at with a finger, and the window never zooms a page in.
    private var capabilities: BrowserInteractionCapabilities {
        BrowserInteractionCapabilities()
    }

    private var pageAccess: BrowserSidebarPageAccess {
        BrowserSidebarPageAccess(pages: model.pages, browser: model.browser, spaceAccess: model.spaceAccess)
    }

    private var utilityCoordinator: BrowserSidebarUtilityCoordinator {
        BrowserSidebarUtilityCoordinator(
            browser: model.browser,
            pages: model.pages,
            spaceAccess: model.spaceAccess
        )
    }

    private var chromeActions: BrowserSidebarChromeActions {
        let create: (() -> Void)? = model.browser.isTemporaryWorkspace ? nil : { createSpace() }
        return BrowserSidebarChromeActions(
            presentSpaceSettings: { presentSpaceSettings(for: $0) },
            // The window's sidebar offers the history of the Space it shows.
            presentHistory: { _ in model.chrome.presentUtility(.history) },
            createSpace: create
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

    private func createSpace() {
        do throws(Rejection) {
            try model.browser.addSpace()
        } catch {
            BrowserNoticeCenter.shared.post(.failure(error.explanation))
            return
        }
        guard let space = model.browser.shownSpace else { return }
        model.pages.select()
        presentSpaceSettings(for: BrowserSpaceRuntimeAssignment(space: space), intent: .newSpace)
    }
}
