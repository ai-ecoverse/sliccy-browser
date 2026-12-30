import SwiftUI

/// The split's disclosure in an opened split's symbol column: the stacked
/// icons. A pointer sidebar shows a chevron in their place while the pointer
/// is over them, and a touch one shows it before them, in the column it stands
/// in while the split is one row. It points down while the split is open, and
/// goes where the sidebar is too narrow for the split to be one row.
struct BrowserSidebarSplitGroupDisclosure: View {
    // MARK: - Variables

    let configuration: BrowserSidebarSplitGroupRowConfiguration
    /// The chevron's point size.
    let glyphSize: CGFloat
    /// The column the stacked icons are centered in.
    let iconWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        if configuration.metrics.alwaysShowsChevron {
            HStack(spacing: BrowserFolderLayout.headerSpacing) {
                // The header stands only over a split whose tabs are listed.
                BrowserSidebarSplitGroupChevron(isListed: true, glyphSize: glyphSize)
                    .opacity(configuration.fitsOneRow ? 1 : 0)
                    .frame(width: configuration.chevronColumn)
                    .accessibilityHidden(true)
                BrowserSidebarSplitGroupIcon(configuration: configuration)
                    .frame(width: iconWidth)
            }
        } else {
            ZStack {
                BrowserSidebarSplitGroupIcon(configuration: configuration)
                    .opacity(isHovering ? 0 : 1)
                BrowserSidebarSplitGroupChevron(
                    isListed: !configuration.isCompact && !reduceMotion, glyphSize: glyphSize
                )
                .opacity(isHovering ? 1 : 0)
                .accessibilityHidden(true)
            }
            .contentShape(.rect)
            .modifier(BrowserPlatformRowHoverModifier(isHovering: $isHovering))
            .animation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion), value: isHovering)
            .animation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion), value: configuration.isCompact)
            .frame(width: iconWidth)
        }
    }
}

/// The split's stacked icons: its tabs' favicons as a small deck, the tab
/// the window shows in front, or the emoji the person chose.
struct BrowserSidebarSplitGroupIcon: View {
    let configuration: BrowserSidebarSplitGroupRowConfiguration

    private var tabScale: Double { BrowserDeviceAppearanceStore.shared.tabSize }

    /// How large each card of the stack draws: a member favicon's size, at
    /// the sidebar's density.
    private var glyphSize: CGFloat {
        configuration.metrics.headerGlyphSize * BrowserSidebarDensity(tabScale).contentScale
    }

    var body: some View {
        Group {
            if let emoji = configuration.emojiIcon {
                Text(emoji)
                    .font(.system(size: glyphSize))
            } else {
                faviconStack
            }
        }
        .frame(
            width: glyphSize * 1.45,
            height: glyphSize
        )
        .accessibilityHidden(true)
    }

    private var faviconStack: some View {
        BrowserSplitDeck(
            members: BrowserSplitDeck.members(
                configuration.members, of: configuration.groupID,
                cards: configuration.context.window.cards(in: configuration.spaceID)),
            focusedID: configuration.focusedMemberID,
            favicons: configuration.context.favicons,
            profileID: configuration.profileID,
            glyphSize: glyphSize)
    }
}
