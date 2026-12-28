import SwiftUI

/// A bar of a wide window's layout, over or under the page.
struct MobileLayoutBar: View {
    // MARK: - Static Variables

    static let rowHeight: CGFloat = 50
    static let spacing: CGFloat = 6
    /// How far a bar stands off a side beside the page, off the window's own
    /// edge, and off one in iPhone Duo's round corners.
    static let sideInset: CGFloat = 4
    static let edgeInset: CGFloat = 12
    static let cornerInset: CGFloat = 28
    /// How far a bar under the page stands off the window's bottom edge.
    static let bottomInset: CGFloat = 12
    /// How far a bar over the page stands off the top of iPhone Duo's round
    /// corners.
    static let cornerTopInset = CrestSpacing.small

    // MARK: - Variables

    let bar: TouchBarPlacement
    let context: MobileLayoutPieceContext

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(bar.rows.enumerated()), id: \.element.id) { index, row in
                MobileLayoutRow(
                    id: row.id, pieces: row.shown, inMore: row.inMore, form: .bar, spacing: Self.spacing,
                    wearsGlass: true, context: context
                )
                .frame(height: Self.rowHeight)
                // The window's own buttons stand beside the first row.
                .padding(context.windowButtonsSide, index == 0 ? CGFloat(bar.startInset) : 0)
            }
        }
        .modifier(
            SpacePagerColorScheme(spaces: context.browser.availableSpaces, shown: context.browser.shownSpace)
        )
        .modifier(
            SpaceForegroundBlend(
                spaces: context.browser.availableSpaces, selectedSpaceID: context.browser.shownSpace?.id)
        )
        .accessibilityElement(children: .contain)
    }
}
