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

    @Environment(\.colorScheme) private var colorScheme
    /// How often the window went to another tab or Space, which clears what
    /// was typed here. Coming back changes nothing, so the field that takes
    /// the keyboard is the one that stays.
    @State private var departures = 0

    var body: some View {
        if let space {
            let resolvedFocusRequest = chrome?.startPageFocusRequest ?? focusRequest
            let isSelected = space.id == browser.selectedSpaceID && tab?.id == browser.shownTab?.id
            let resolvedPalettePresented = chrome?.isCommandPalettePresented ?? isCommandPalettePresented
            let resolvedCommands = commands ?? makeCommands?()
            let standIn = tab == nil ? standInTabID(in: space) : nil
            BrowserStartPage(
                browser: browser,
                space: space,
                isPrivateBrowsing: browser.isPrivateBrowsing,
                selectedTabID: tab?.id ?? standIn,
                isSourceAvailable: isSourceAvailable,
                isCommandPaletteObscured: resolvedPalettePresented,
                layout: .macOSPage,
                focusRequest: tab == nil ? nil : resolvedFocusRequest &+ departures,
                promotion: tab.map { tab in
                    BrowserStartPagePromotion(
                        namespace: tabPromotionNamespace,
                        id: BrowserTabPromotionID.value(for: tab.id)
                    )
                },
                // The page shows the Space's backdrop, so its title reads in
                // the Space's scheme, as the sidebar's text does.
                headerColorScheme: space.shown.paint.colorScheme(over: colorScheme),
                paletteSurface: standIn == nil ? .embedded : .preview,
                commands: resolvedCommands,
                didCommitPalettePick: { pages.select() }
            )
            .transformEnvironment(\.spaceContentIsInteractive) { $0 = $0 && !resolvedPalettePresented }
            .transformEnvironment(\.commandPaletteFocusesOnShow) { $0 = $0 && isSelected }
            .onChange(of: isSelected) { _, isSelected in
                if !isSelected { departures &+= 1 }
            }
        } else {
            BrowserUnloadedPageSurface()
        }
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
