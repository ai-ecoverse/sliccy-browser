import SwiftUI

/// The circle a row carries while its sidebar picks: empty, or filled with a
/// check once the row is picked. It draws in the text's own color, so it reads
/// on every Space's colors, on the shown tab's plate and on a page's.
struct BrowserTabPickMark: View {
    // MARK: - Static Variables

    /// How large the circle draws on a row.
    static let rowSize: CGFloat = 23
    /// How large it draws in the corner of a pinned tab.
    static let tileSize: CGFloat = 19

    // MARK: - Variables

    let isPicked: Bool
    var size: CGFloat = rowSize

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    var body: some View {
        Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
            .symbolRenderingMode(.palette)
            .foregroundStyle(
                isPicked
                    ? Color.primary.perceptualForeground(in: colorScheme)
                    : Color.primary.opacity(CrestOpacity.disabledGlyph),
                Color.primary
            )
            .font(.system(size: size))
            .contentTransition(.opacity)
            .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: isPicked)
    }
}

/// The circle at the end of a row or a card's head, in the place of its close
/// button, as a touch target of its own. The row itself says whether it is
/// picked and picks as it is pressed, so VoiceOver passes over the circle. It
/// has a name all the same: a named group around it shows it anyway.
struct BrowserTabPickButton: View {
    // MARK: - Variables

    /// What the row stands for: a tab, the first tab of a split, or a folder.
    let item: BrowserSelectionItemID
    let context: BrowserSidebarListContext

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?

    // MARK: - Actions - Presentation

    var body: some View {
        let target = context.capabilities.trailingControlMetrics.controlSize
        let isPicked = context.picks(item)
        Button(action: press) {
            BrowserTabPickMark(isPicked: isPicked)
                .frame(width: target.width, height: target.height)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .transition(.opacity)
        .accessibilityLabel("Select")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityHidden(true)
    }

    // MARK: - Actions - Picking

    /// Picks the row or lets go of it, unless the press ended a drag.
    private func press() {
        guard sidebarInteraction?.sidebarReorderState.suppressesActivation != true else { return }
        BrowserSidebarPicks.press(item, in: context)
    }
}
