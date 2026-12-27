import SwiftUI

/// The parts of a tab's row too short across for them, floated out of it in
/// one cluster where the core stands them: each part on its plate, pictured,
/// on a flyout floating over whatever lies beside the row, and the lit
/// plate, which glides from part to part. The lit part's name hangs on the
/// cluster's side away from the row, where neither the cluster nor the
/// carried tab covers it.
///
/// The parts stand from the cluster's left edge, so they are placed left to
/// right in every language, while each picture and name reads in the ambient
/// direction.
struct BrowserSidebarTabDropCluster: View {
    // MARK: - Static Variables

    /// How round the cluster's corners are, and how far each part's plate
    /// stands in from its room.
    private static let cornerRadius = CrestRadius.compact
    private static let partInset = CrestSpacing.extraExtraSmall

    // MARK: - Variables

    let highlight: BrowserSidebarTabDrop.Highlight
    let floating: BrowserSidebarTabDrop.Floating
    let reduceMotion: Bool

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        let ground = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        let plate = RoundedRectangle(cornerRadius: Self.cornerRadius - Self.partInset, style: .continuous)
        ZStack(alignment: .topLeading) {
            ForEach(Array(highlight.parts.enumerated()), id: \.offset) { index, _ in
                place(BrowserSidebarTabDropPartPlate(shape: plate, isLit: false), at: index, inset: Self.partInset)
            }
            place(BrowserSidebarTabDropPartPlate(shape: plate, isLit: true), at: highlight.lit, inset: Self.partInset)
                .animation(CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion), value: highlight.lit)
            ForEach(Array(highlight.parts.enumerated()), id: \.offset) { index, part in
                place(
                    BrowserSidebarTabDropPartLabel(part: part, isLit: index == highlight.lit, isNamed: false)
                        .environment(\.layoutDirection, layoutDirection),
                    at: index,
                    inset: 0)
            }
        }
        .frame(width: floating.frame.width, height: floating.frame.height, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .crestFloatingFlyoutStyle(in: ground)
        .crestElevation(.panel)
        .overlay(alignment: floating.namesAbove ? .bottom : .top) {
            BrowserSidebarTabDropBubble(part: highlight.litPart)
                .offset(y: (floating.frame.height + CrestSpacing.small) * (floating.namesAbove ? -1 : 1))
                .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: highlight.lit)
        }
    }

    // MARK: - Actions - Placing

    /// `view` in the room the part at `index` takes in the cluster, drawn in
    /// by `inset`.
    private func place(_ view: some View, at index: Int, inset: CGFloat) -> some View {
        let room =
            floating.parts.indices.contains(index)
            ? floating.parts[index].offsetBy(dx: -floating.frame.minX, dy: -floating.frame.minY) : .zero
        let inner = room.insetBy(dx: inset, dy: inset)
        let shown = inner.isNull ? CGRect(origin: room.origin, size: .zero) : inner
        return
            view
            .frame(width: max(0, shown.width), height: max(0, shown.height))
            .offset(x: shown.minX, y: shown.minY)
    }
}
