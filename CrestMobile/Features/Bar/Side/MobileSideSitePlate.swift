import SwiftUI

/// The address as the column has it: the site's icon, which opens the palette,
/// and under it the two controls the bar's layout stands in the address.
struct MobileSideSitePlate: View {
    // MARK: - Variables

    let context: MobileBarContext
    let address: String
    let openPalette: () -> Void
    /// Moves to the tab before or after the shown one, for VoiceOver.
    let stepTab: (AdjacentDirection) -> Void

    private var browser: BrowserStore { context.browser }
    private var page: MobileBrowserPage? { context.pageActions?.activePage }

    // MARK: - Actions - Drawing

    var body: some View {
        MobileSidePlate(loadingProgress: page?.live.isLoading == true ? page?.estimatedProgress ?? 0 : nil) {
            siteIcon
            if let lead = context.lead {
                MobileBarPieceView(piece: lead, context: context, place: .column)
            }
            if let trail = context.fitted.trail {
                MobileBarPieceView(piece: trail, context: context, place: .column)
            }
        }
        // The site's icon always stands here, so what a site asks waits for
        // the person whether or not Site Controls have a button of their own.
        .pagePermissionHost(page?.sitePermissionRequests)
    }

    private var siteIcon: some View {
        Button(action: openPalette) {
            if let tab = browser.shownTab {
                TabStateFaviconView(
                    tab: tab, favicons: browser.core.state.favicons, profileID: browser.shownSpace?.profileID,
                    size: MobileSideLayout.siteIconSize)
            } else {
                Image(systemName: "magnifyingglass")
            }
        }
        .buttonStyle(CrestGlassButtonStyle(wearsGlass: false))
        .modifier(MobileTabStepActions(step: stepTab, showTabs: context.showTabsFromAddress))
        .accessibilityLabel(address.isEmpty ? "Address and search" : "Address, \(address)")
        .accessibilityHint("Opens the command palette")
        .accessibilityIdentifier("address-display")
    }
}
