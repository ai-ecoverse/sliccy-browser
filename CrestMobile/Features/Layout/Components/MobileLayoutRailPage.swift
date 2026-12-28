import SwiftUI

/// One Space's page in a sidebar that is a rail: what pages with the Space, as
/// icons one over another.
struct MobileLayoutRailPage: View {
    // MARK: - Variables

    let space: SpaceModel
    let isSelected: Bool
    let items: [LayoutItem]
    /// The columns the side stands on.
    let grid: LayoutGrid
    let context: MobileLayoutPieceContext

    var body: some View {
        VStack(spacing: CrestSpacing.extraSmall) {
            if context.spaceAccess.isLocked(space) {
                MobileLayoutUnlockButton(space: space, showsTitle: false, context: context)
                    .dynamicTypeSize(...MobileLayoutPieceForm.rail.largestText)
            } else {
                MobileLayoutSideLines(items: items, isRail: true, grid: grid, context: context.of(space))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, CrestSpacing.small)
        .allowsHitTesting(isSelected)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(BrowserSpaceAccessibilityID.sidebar(space.id))
        .accessibilityLabel("\(space.settings.name) Space sidebar")
        .accessibilityHidden(!isSelected)
    }
}
