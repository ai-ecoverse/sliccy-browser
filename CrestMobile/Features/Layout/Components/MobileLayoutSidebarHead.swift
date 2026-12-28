import SwiftUI

/// The lines of a sidebar's layout over the pages of its Spaces, and the top
/// group of the system's column beside it.
struct MobileLayoutSidebarHead: View {
    // MARK: - Variables

    let arrangement: MobileSideArrangement
    let configuration: MobileBrowserSidebarContentConfiguration

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement

    private var context: MobileLayoutPieceContext { arrangement.pieces }

    /// The Library's view the sidebar shows, whose search takes the address
    /// field's place, or a line of its own under the rest.
    private var utilitySurface: BrowserUtilitySurface? {
        configuration.utilityPresentationStyle == .inline ? configuration.context.utilityPresentation.surface : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if controlPlacement.movesControlsToToolbar {
                Color.clear
                    .frame(height: 0)
                    .accessibilityHidden(true)
                    .toolbar {
                        MobileLayoutColumnItems(
                            pieces: arrangement.column?.upper ?? [],
                            placement: controlPlacement.pageControlsPlacement, context: context)
                        ornamentAddress
                    }
                    .mobileOrnamentInk()
            }
            VStack(spacing: arrangement.isRail ? MobileLayoutSideLines.spacing : MobileLayoutSideLines.lineSpacing) {
                ForEach(Array(arrangement.headLines.enumerated()), id: \.element.id) { index, line in
                    MobileLayoutLineView(
                        line: line, isRail: arrangement.isRail, grid: arrangement.grid,
                        startInset: index == 0 ? arrangement.firstLineInset : 0, context: context
                    ) { itemView($0) }
                }
                if let utilitySurface, !arrangement.holdsAddress { search(utilitySurface) }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, arrangement.topInset + CrestSpacing.extraSmall)
            .padding(.bottom, CrestSpacing.extraSmall)
        }
    }

    // MARK: - Actions - Drawing

    /// The page's address in visionOS's toolbar while the sidebar that holds
    /// its field is hidden.
    @ToolbarContentBuilder private var ornamentAddress: some ToolbarContent {
        if controlPlacement.standsInOrnament, arrangement.sidebarHoldsAddress, !configuration.sidebarIsPresented,
            !context.isArranging
        {
            let address = context.addressConfiguration(holding: .none)
            ToolbarItem(placement: controlPlacement.pageControlsPlacement) {
                MobileOrnamentAddressButton(
                    address: address.displayAddress, isSecure: address.isSecure, open: context.openLocation)
            }
        }
    }

    @ViewBuilder private func itemView(_ item: LayoutItem) -> some View {
        if item.isAddress, let utilitySurface {
            search(utilitySurface)
        } else {
            MobileLayoutSideLine(item: item, isRail: arrangement.isRail, context: context)
        }
    }

    private func search(_ surface: BrowserUtilitySurface) -> some View {
        BrowserUtilitySearchToolbar(
            surface: surface, searchText: configuration.context.utilitySearchText,
            morphNamespace: configuration.compactChromeNamespace,
            morph: .utilitySearch(spaceID: configuration.context.browser.selectedSpaceID)
        )
        .padding(.horizontal, MobileLayoutSideLines.inset)
        .transition(.opacity.combined(with: .move(edge: .trailing)))
    }
}
