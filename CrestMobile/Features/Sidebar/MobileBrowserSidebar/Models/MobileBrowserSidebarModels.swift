import CoreGraphics
import SwiftUI

/// The compact shell's half of the sidebar: its layout choices, its namespaces,
/// and the closures only this shell can answer.
///
/// Everything the sidebar itself owns arrives in `context`. What is left here is
/// what the adaptive shell decides for one placement — where the utility lists
/// come up, whether the pager paints its own ground, whether the bottom inset is
/// held open — plus the page-facing bindings a single compact page needs.
struct MobileBrowserSidebarContentConfiguration {
    let context: BrowserSidebarContext
    let pages: MobileBrowserPageStore
    let compactChromeNamespace: Namespace.ID
    /// Whether the address field holds its identity for the command palette
    /// or has handed it to the open palette.
    let commandPaletteHandoff: BrowserCommandPaletteHandoff
    let tabPromotionNamespace: Namespace.ID
    let address: Binding<String>
    let isAddressEditing: Binding<Bool>
    let spaceActionsConfiguration: MobileSpaceActionsConfiguration
    let utilityPresentationStyle: MobileBrowserSidebarUtilityPresentationStyle
    let showsPageBackdrop: Bool
    let reservesBottomChromeInset: Bool
    let sidebarToggleAction: BrowserSidebarToggleAction
    let activateAddress: (() -> Void)?
    let selectTab: (UUID) -> Void
    let submitAddress: () -> Void
    let openNewTab: () -> Void
    let showsBottomSpaceSwitcher: Bool
    let compactPageIsFullyPresented: Bool
    /// Whether the person sees the tab list now. See
    /// `MobileBrowserSidebarSurface.listIsOnScreen`.
    let listIsOnScreen: Bool
    let closePrivateBrowsing: () -> Void
    let toggleSidebar: () -> Void
    let showsSidebarToggle: Bool
    let sidebarIsPresented: Bool
    let sidebarIsDocked: Bool

    // MARK: - Actions - Reading

    /// The list of the Space the window shows, for chrome beside the list that
    /// acts on its rows.
    @MainActor var shownListContext: BrowserSidebarListContext? {
        let browser = context.browser
        guard let space = browser.shownSpace, let window = browser.windowModel else { return nil }
        return BrowserSidebarListContext(
            space: space, window: window, favicons: browser.core.state.favicons, browser: browser,
            spaceAccess: context.spaceAccess, pageAccess: context.pageAccess,
            tabActions: BrowserSidebarTabActions(
                assignment: BrowserSpaceRuntimeAssignment(space: space), browser: browser,
                reorderState: context.sidebarInteraction.sidebarReorderState, pages: pages,
                spaceAccess: context.spaceAccess),
            capabilities: context.capabilities, select: selectTab)
    }
}

/// The sidebar's utility sheets and Space foreground.
struct MobileBrowserSidebarPresentationConfiguration {
    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    let selectedColorScheme: ColorScheme
    let showsPasswords: Binding<Bool>
    let presentedSpaceSheet: Binding<MobileBrowserSidebarSpaceSheet?>
    let selectedSpaceAssignment: BrowserSpaceRuntimeAssignment?
    let selectTab: (UUID) -> Void
    let openURL: (URL) -> Void
    let openSettings: () -> Void
}

struct MobileSpaceActionsConfiguration {
    let showSettings: () -> Void
    let libraryIsOpen: Bool
    let toggleLibrary: () -> Void
    /// Opens the Library on one of its lists.
    let openLibraryList: (BrowserUtilitySurface) -> Void
    let recordLibraryButtonFrame: (CGRect) -> Void
    let togglePrivateBrowsing: () -> Void
}
