import SwiftUI

/// A Space's Library in place of its tabs: its pages, the row that picks
/// what it lists, the list's filters and the list itself, in rows or tiles,
/// top to bottom. Its search stands where the address
/// field does, above the Space's pages, so it stays put while they move;
/// with the address bar on top of the page it heads the list instead.
///
/// A Space beside the shown one draws its Library too, so a swipe between
/// Spaces carries their lists as it carries their tabs.
struct SpaceSidebarUtilityContent: View {
    let surface: BrowserUtilitySurface
    let space: SpaceModel
    let browser: BrowserStore
    let favicons: FaviconAssets
    @Binding var searchText: String
    let commandSurfaceNamespace: Namespace.ID
    let downloads: [DownloadState]
    let actions: BrowserUtilityListActions
    let dismissOnBlankSpace: () -> Void
    /// Shows another of the Library's views in its place.
    let chooseSurface: (BrowserUtilitySurface) -> Void
    /// Opens one of the Library's pages.
    let openPage: (BrowserLibraryPage) -> Void
    /// Whether the search heads the list, where the address bar stands on
    /// top of the page rather than in the sidebar.
    var showsSearch = false
    var searchFocusRequest = 0
    var consumeSearchFocusRequest: @MainActor (Int, BrowserUtilitySurface) -> Bool = { _, _ in false }

    @Bindable private var appearance = BrowserDeviceAppearanceStore.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.sidebarSpacePresentation) private var presentation

    var body: some View {
        VStack(spacing: 0) {
            if showsSearch {
                BrowserUtilitySearchToolbar(
                    surface: surface,
                    searchText: $searchText,
                    morphNamespace: commandSurfaceNamespace,
                    morph: .utilitySearch(spaceID: space.id),
                    space: space.identity,
                    focusRequest: searchFocusRequest,
                    consumeFocusRequest: consumeSearchFocusRequest
                )
                .modifier(SurfaceToneAppearance())
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
            }

            BrowserLibraryPageTiles(pages: BrowserLibraryPage.all, open: openPage)
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
                .padding(.top, CrestSpacing.small)

            BrowserLibraryViewPicker(surface: surface, accent: tabAccent, choose: chooseSurface)
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
                .padding(.top, CrestSpacing.small)
                .padding(.bottom, CrestSpacing.extraExtraSmall)

            BrowserUtilityListContent(
                surface: surface,
                space: space,
                browser: browser,
                downloads: downloads,
                searchText: searchText,
                filter: .everything,
                actions: actions,
                dismissOnBlankSpace: dismissOnBlankSpace,
                favicons: favicons,
                layout: appearance.libraryLayout
            )
            // The cover's shimmer stands for the list's spinner, unless
            // Reduce Motion or Reduce Transparency stills it; then the
            // spinner stays.
            .environment(\.browserUtilityListLoadingIsCovered, !reduceMotion && !reduceTransparency)
            .overlayPreferenceValue(BrowserUtilityListLoadingKey.self) { isLoading in
                SpaceSidebarLibraryLoadingCover(isLoading: isLoading, spaceID: space.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The accent the Space's tabs wear, which the picker's chosen view lies
    /// on.
    private var tabAccent: Color {
        (appearance.tabs.color ?? presentation?.branding.primaryColor ?? SpaceBranding.fallbackColor).color
    }
}
