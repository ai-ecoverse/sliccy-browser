import SwiftUI
import UIKit

struct MobileCompactPageBackdrop: View {
    // MARK: - Static Variables

    /// Whether a page stands on its own theme colour rather than the Space's
    /// atmosphere.
    private static let usesPageThemeBackdrop = true

    // MARK: - Variables

    let isStartPage: Bool
    let hasSelectedPage: Bool
    let pageThemeColor: UIColor?
    let underPageBackgroundColor: UIColor?
    let space: SpaceModel?

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(\.mobileBrowserIsOnClosedDisplay) private var isOnClosedDisplay

    /// Whether the closed iPhone Duo's toolbar stands beside the page, on the
    /// Space's theme.
    private var showsSpaceBesidePage: Bool { isOnClosedDisplay && controlPlacement.pageStandsBesideToolbar }

    var body: some View {
        if Self.usesPageThemeBackdrop,
            !showsSpaceBesidePage,
            !isStartPage,
            hasSelectedPage
        {
            Color(
                uiColor: pageThemeColor
                    ?? underPageBackgroundColor
                    ?? .systemBackground
            )
            .ignoresSafeArea()
        } else {
            BrowserWindowAtmosphere(space: space)
                .ignoresSafeArea()
        }
    }
}
