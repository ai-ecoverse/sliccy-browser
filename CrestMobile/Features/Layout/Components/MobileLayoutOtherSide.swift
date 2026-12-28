import SwiftUI

/// The side of a wide window without the open tabs, beside the page.
struct MobileLayoutOtherSide: View {
    // MARK: - Variables

    let side: TouchSidePlacement
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement

    /// The room over its first line: for the window's own buttons, and for the
    /// round corners of a display with the system's column or of a visionOS
    /// window.
    private var topInset: CGFloat {
        controlPlacement.runsDownSide || controlPlacement.standsInOrnament
            ? MobileBrowserRootLayout.displayCornerClearance : CGFloat(side.topInset)
    }

    var body: some View {
        VStack(spacing: CrestSpacing.small) {
            MobileLayoutSideLines(
                items: side.parts.head + side.parts.body, isRail: side.isRail, grid: side.grid,
                firstLineInset: max(0, CGFloat(side.headInset) - MobileLayoutSideLines.inset), context: context)
            Spacer(minLength: 0)
            MobileLayoutSideLines(
                items: side.parts.foot, isRail: side.isRail, grid: side.grid, wearsGlass: true, context: context)
        }
        .padding(.top, topInset + CrestSpacing.small)
        .padding(.bottom, CrestSpacing.medium)
        .frame(width: CGFloat(side.width))
        .frame(maxHeight: .infinity)
        .modifier(
            SpacePagerColorScheme(spaces: context.browser.availableSpaces, shown: context.browser.shownSpace)
        )
        .modifier(
            SpaceForegroundBlend(
                spaces: context.browser.availableSpaces, selectedSpaceID: context.browser.shownSpace?.id)
        )
        // The keyboard covers its foot, as it does the sidebar's.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .accessibilityElement(children: .contain)
    }
}
