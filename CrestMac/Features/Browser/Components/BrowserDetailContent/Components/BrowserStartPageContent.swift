import SwiftUI

struct BrowserStartPageContent: View {
    /// The tab this start page belongs to.
    ///
    /// Split View renders one of these per card, so the surface can no longer
    /// assume it is speaking for the selected tab. Every action still routes
    /// through `BrowserStore.isPaletteSourceAvailable`, which answers "unavailable"
    /// for a card that is not the focused one — an unfocused start page reads
    /// but does not act until a click makes it the focused card.
    let tab: TabStateModel?
    let space: SpaceModel?
    let browser: BrowserStore
    let pages: BrowserPagePool
    let spaceAccess: BrowserSpaceAccessController
    let tabPromotionNamespace: Namespace.ID
    let focusRequest: Int
    let isCommandPalettePresented: Bool
    /// The window's commands, which the page's palette offers once what is
    /// typed matches one. They run exactly as they do from the overlay.
    var commands: BrowserCommandPaletteCommandRegistry? = nil
    var chrome: BrowserChromeState? = nil
    var makeCommands: (() -> BrowserCommandPaletteCommandRegistry)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let space {
            let resolvedFocusRequest = chrome?.startPageFocusRequest ?? focusRequest
            let resolvedPalettePresented = chrome?.isCommandPalettePresented ?? isCommandPalettePresented
            let resolvedCommands = commands ?? makeCommands?()
            let standIn = tab == nil ? standInTabID(in: space) : nil
            BrowserStartPage(
                browser: browser,
                space: space,
                isPrivateBrowsing: browser.isPrivateBrowsing,
                selectedTabID: tab?.id ?? standIn,
                isSourceAvailable: isSourceAvailable,
                selectTab: selectStartPageTab,
                openURL: openStartPageURL,
                isCommandPaletteObscured: resolvedPalettePresented,
                layout: .macOSPage,
                focusRequest: space.id == browser.selectedSpaceID && tab != nil && tab?.id == browser.shownTab?.id
                    ? resolvedFocusRequest
                    : nil,
                promotion: tab.map { tab in
                    BrowserStartPagePromotion(
                        namespace: tabPromotionNamespace,
                        id: BrowserTabPromotionID.value(for: tab.id)
                    )
                },
                // The page shows the Space's backdrop, so its title reads in
                // the Space's scheme, as the sidebar's text does.
                headerColorScheme: space.settings.look.shown.colorScheme(over: colorScheme),
                paletteSurface: standIn == nil ? .embedded : .preview,
                commands: resolvedCommands,
                didCommitPalettePick: { pages.select() }
            )
        } else {
            BrowserUnloadedPageSurface()
        }
    }

    private func openStartPageURL(
        _ source: BrowserTabRuntimeAssignment,
        _ url: URL
    ) -> Bool {
        return withAnimation(
            CrestMotion.contentNavigation.unlessReducingMotion(reduceMotion)
        ) {
            BrowserStartPageNavigationAction(
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess
            ).perform(source, url: url)
        }
    }

    private func selectStartPageTab(
        _ source: BrowserTabRuntimeAssignment,
        _ target: BrowserTabRuntimeAssignment
    ) -> Bool {
        guard
            let destination = browser.paletteTarget(target, from: source, accessController: spaceAccess)
        else { return false }
        browser.selectSpace(destination.space.id)
        browser.selectTab(destination.tab.id)
        pages.select()
        return true
    }

    /// The tab whose place a Start Page drawn for no tab takes in `space`, a
    /// Space the window doesn't show: the one the window shows on entering
    /// it, where entering opens a Start Page in place of its unloaded page.
    /// The page's palette lists the rows the Start Page the window lands on
    /// does, and acts for nothing until then.
    private func standInTabID(in space: SpaceModel) -> UUID? {
        guard space.id != browser.shownSpace?.id else { return nil }
        return browser.focusedCard(in: space)?.id
    }

    private func isSourceAvailable(
        _ source: BrowserTabRuntimeAssignment
    ) -> Bool {
        browser.isPaletteSourceAvailable(source, accessController: spaceAccess)
    }
}
