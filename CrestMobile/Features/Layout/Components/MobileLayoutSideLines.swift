import SwiftUI

/// Lines of a side of a wide window's layout, one under another: rows of
/// buttons, and pieces that have a line to themselves.
struct MobileLayoutSideLines: View {
    // MARK: - Static Variables

    /// How far a side's lines stand off its edges and from each other, as on the
    /// Mac.
    static let inset = CGFloat(LayoutPieceKind.sideInsetPoints)
    static let lineSpacing = inset
    /// How far what a piece holds stands off its well's sides beside other
    /// pieces, close enough that arranging the window leaves it as it stands.
    static let sharedWellInset: CGFloat = 3
    /// How far apart the buttons of a line are.
    static let spacing: CGFloat = 4

    // MARK: - Variables

    let items: [LayoutItem]
    let isRail: Bool
    /// The columns the side stands on.
    let grid: LayoutGrid
    /// The room the window's own buttons take beside the first line.
    var firstLineInset: CGFloat = 0
    var wearsGlass = false
    let context: MobileLayoutPieceContext

    var body: some View {
        VStack(spacing: isRail ? Self.spacing : Self.lineSpacing) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                MobileLayoutLineView(
                    line: line, isRail: isRail, grid: grid, startInset: index == 0 ? firstLineInset : 0,
                    context: context
                ) { item in
                    MobileLayoutSideLine(item: item, isRail: isRail, wearsGlass: wearsGlass, context: context)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions - Reading

    private var lines: [BrowserLayoutLine] {
        BrowserLayoutLine.lines(of: items, columns: grid.count, inRail: isRail, core: context.browser.core)
    }
}
