import SwiftUI

/// What stands for the shown Space's tabs where nothing of them may show: a
/// lock while the Space is locked, and in the layout editor, plain chips in
/// the piece's form, so no title, icon or folder of the person's reaches the
/// editor, its lifted copies or VoiceOver.
struct BrowserLayoutBrowsingStandIn: View {
    // MARK: - Static Variables

    /// How many chips the editor draws for a piece of tabs.
    private static let chipCount = 3

    // MARK: - Variables

    let kind: LayoutPieceKind
    let form: BrowserLayoutPieceForm
    /// Whether the Space is locked, which shows a lock in place of the chips.
    let isLocked: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if isLocked {
                Image(systemName: "lock.fill")
                    .font(CrestTypography.compactControlGlyph)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: form.isAcross ? .infinity : BrowserLayoutPlan.span(2))
            } else if form.isAcross {
                HStack(spacing: BrowserLayoutPlan.gutter) {
                    ForEach(0..<Self.chipCount, id: \.self) { _ in chip }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: BrowserLayoutPlan.gutter) {
                    ForEach(0..<Self.chipCount, id: \.self) { _ in chip }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLocked ? Text("Locked") : Text(kind.title))
    }

    /// A tab's chip, or a pin's tile, rounded as the strip's are: a cell
    /// for a pin and down a rail, the row's share for a tab across it, and
    /// a tab row's height down a side.
    private var chip: some View {
        let isCell = form.isRail || (form.isAcross && kind.role.standsAsPins)
        return RoundedRectangle(cornerRadius: BrowserLayoutPlan.chipRadius, style: .continuous)
            .fill(Color.primary.opacity(CrestOpacity.hover))
            .frame(
                width: isCell ? BrowserLayoutPlan.unit : nil,
                height: form.isAcross || form.isRail ? BrowserLayoutPlan.unit : Self.tabRowHeight
            )
            .frame(maxWidth: isCell ? nil : .infinity)
    }

    /// How tall a tab's row stands down a side, at the person's tab size.
    private static var tabRowHeight: CGFloat {
        BrowserSidebarDensity.current.rowHeight(base: CrestLayout.sidebarRowHeight, touch: false)
    }
}
