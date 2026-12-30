import SwiftUI

/// A split's stacked icons leading its tabs across a bar: the deck, or the
/// emoji the person chose for the split, and a chevron in its place under
/// the pointer, which collapses the split to its tabs' favicons or opens it
/// again.
struct BrowserLayoutSplitDeck: View {
    // MARK: - Static Variables

    /// How large each card of the deck, or the emoji, draws.
    private static let glyphSize: CGFloat = 14

    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let row: SidebarRow
    let isCollapsed: Bool
    let toggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    // MARK: - Actions - Presentation

    var body: some View {
        Button(action: toggle) {
            ZStack {
                Group {
                    if let emoji = space.splitGroups.first(where: { $0.id == row.id })?.displayEmojiIcon {
                        Text(emoji)
                            .font(.system(size: Self.glyphSize))
                    } else {
                        BrowserSplitDeck(
                            members: BrowserSplitDeck.members(
                                row.members.compactMap { space.shownTab($0) }, of: row.id,
                                cards: model.browser.windowModel?.cards(in: space.id)),
                            focusedID: model.browser.selectedTabID(in: space.id),
                            favicons: model.browser.core.state.favicons, profileID: space.profileID,
                            glyphSize: Self.glyphSize
                        )
                    }
                }
                .opacity(isHovering ? 0 : 1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isCollapsed || reduceMotion ? 0 : 180))
                    .flipsForRightToLeftLayoutDirection(true)
                    .opacity(isHovering ? 1 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(height: BrowserLayoutGrid.plateHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .crestInteractiveSurface(isSelected: false, isHovering: isHovering, cornerRadius: BrowserLayoutPlan.chipRadius)
        .onHover { isHovering = $0 }
        .animation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion), value: isHovering)
        .animation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion), value: isCollapsed)
        .help(Text(isCollapsed ? "Show Tabs" : "Collapse to Icons"))
        .accessibilityLabel(Text(isCollapsed ? "Show Tabs" : "Collapse to Icons"))
    }
}
