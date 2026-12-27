import SwiftUI

/// What heads a Space's Library on iPhone and iPad, as on the Mac: the pages
/// it opens, then the row that picks what it lists.
struct MobileLibraryHeader: View {
    // MARK: - Static Variables

    /// The pages the Library offers on iPhone and iPad: Settings, since the
    /// Space manager is the Mac's.
    private static let pages = [BrowserLibraryPage.settings]

    // MARK: - Variables

    let surface: BrowserUtilitySurface
    let space: SpaceModel
    /// Shows another of the Library's views in its place.
    let choose: (BrowserUtilitySurface) -> Void
    /// Opens one of the Library's pages.
    let open: (BrowserLibraryPage) -> Void

    var body: some View {
        VStack(spacing: CrestSpacing.small) {
            BrowserLibraryPageTiles(pages: Self.pages, open: open)
            BrowserLibraryViewPicker(surface: surface, accent: tabAccent, choose: choose)
        }
    }

    /// The colour the Space's tabs wear.
    private var tabAccent: Color {
        (BrowserDeviceAppearanceStore.shared.tabs.color ?? space.settings.paint.primary).color
    }
}
