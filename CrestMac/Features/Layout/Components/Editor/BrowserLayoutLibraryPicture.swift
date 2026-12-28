import SwiftUI

/// The Library button as the layout editor shows it, and the page of a Space
/// beside the shown one: the sidebar's own button, with the pile of new files
/// and the badge that counts them, as its corner lays them over it, standing
/// still.
struct BrowserLayoutLibraryPicture: View {
    // MARK: - Variables

    let context: BrowserLayoutPieceContext
    /// The size the button stands at where it is placed.
    let controlSize: CGSize
    /// The Library's view the button opens, whether new files pile on it, and
    /// how it stands, as the button's own say.
    var surface = BrowserUtilitySurface.library
    var carriesDownloads = true
    var form = BrowserLayoutPieceForm.row

    @Environment(\.layoutDirection) private var layoutDirection
    /// A list of downloads of the picture's own, which never opens, so the
    /// window's Library is left alone.
    @State private var quietFlyout = BrowserSidebarLibraryFlyoutPresentation()

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserSidebarLibraryButton(
            context: context.sidebar, flyout: quietFlyout, surface: surface, carriesDownloads: carriesDownloads,
            form: form
        )
        .labelStyle(.iconOnly)
        .buttonStyle(CrestChromeButtonStyle(controlSize: controlSize))
        .overlayPreferenceValue(BrowserSidebarLibraryFlyout.CornerAnchor.self) { corner in
            if let corner {
                GeometryReader { proxy in
                    BrowserSidebarLibraryCornerLayer(
                        context: context.sidebar,
                        region: BrowserLayoutListRegion(
                            control: proxy[corner.bounds], form: corner.form, in: proxy, reading: layoutDirection),
                        presentation: quietFlyout)
                }
            }
        }
        // The picture's corner is its own: the window lays its pile over
        // the button alone.
        .transformPreference(BrowserSidebarLibraryFlyout.CornerAnchor.self) { $0 = nil }
        .environment(\.browserLayoutIsPicture, true)
        .allowsHitTesting(false)
    }
}
