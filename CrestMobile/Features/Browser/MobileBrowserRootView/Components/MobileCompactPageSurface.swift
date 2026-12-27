import SwiftUI

struct MobileCompactPageSurface<Backdrop: View, Detail: View>: View {
    // MARK: - Static Variables

    /// Whether a downward swipe may dismiss the full-screen page.
    private static var allowsInteractiveDismissal: Bool { false }

    // MARK: - Variables

    let selectedTab: TabStateModel?
    /// The window's notices, which show over the page unless a sheet over it
    /// shows them instead.
    let notices: BrowserNotices
    let showsNotices: Bool
    let reduceMotion: Bool
    /// Whether the page rises over setup as setup hands over, where the tab
    /// it would grow from lies hidden under setup.
    let risesOverSetup: Bool
    let tabPromotionNamespace: Namespace.ID
    let completePagePresentation: () -> Void
    /// The scheme the page's side toolbar draws in, or nil for the system's.
    let toolbarColorScheme: ColorScheme?
    /// How this page lays out where it fills the closed iPhone Duo, or nil for
    /// the controls' usual side toolbar.
    let closedDisplay: MobileBrowserControlPlacement?
    /// Whether that page hides the clock beside the camera.
    let hidesClock: Bool
    /// The room a bar at the page's top takes, which the notices start under.
    let topBarRoom: CGFloat
    let backdrop: Backdrop
    let detail: Detail

    /// Whether this page rose over setup, kept as it was when the page came
    /// up, so the page stays the same view once setup goes from under it.
    @State private var roseOverSetup: Bool?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.customizeLayout) private var customizeLayout

    @ViewBuilder
    var body: some View {
        let page = ZStack {
            backdrop
            detail
        }
        .interactiveDismissDisabled(
            !Self.allowsInteractiveDismissal
        )
        .onAppear {
            if roseOverSetup == nil { roseOverSetup = risesOverSetup }
            completePagePresentation()
        }
        .overlay(alignment: .top) {
            if showsNotices {
                BrowserNoticeLayer(
                    notices: notices,
                    alignment: .top,
                    topInset: topBarRoom + MobileBrowserRootLayout.compactOverlayTopPadding,
                    sideInset: MobileBrowserRootLayout.displayEdgeMargin
                )
            }
        }
        // The page covers the window, so it carries its own side toolbar; the
        // zoom below stays on the presentation's outermost view.
        .modifier(
            MobileBrowserSideToolbarHost(
                colorScheme: toolbarColorScheme, closedDisplay: closedDisplay, hidesClock: hidesClock)
        )
        .overlay {
            // Over the side toolbar too, since a carried button goes there.
            if let model = customizeLayout?.model, model.bar.editing.isActive {
                MobileBarEditorColumn(bar: model.bar)
                    .environment(\.colorScheme, toolbarColorScheme ?? colorScheme)
                    .transition(.opacity)
                MobileBarLift(
                    bar: model.bar,
                    siteName: model.browser.shownTab?.displayAddress.map { BrowserAddressPresentation($0).domain })
            }
        }

        if reduceMotion || (roseOverSetup ?? risesOverSetup) {
            page
        } else if let selectedTab,
            selectedTab.isPromotionSource(isSelected: true)
        {
            page.navigationTransition(
                .zoom(
                    sourceID: BrowserTabPromotionID.value(for: selectedTab.id),
                    in: tabPromotionNamespace
                )
            )
        } else {
            page
        }
    }
}
