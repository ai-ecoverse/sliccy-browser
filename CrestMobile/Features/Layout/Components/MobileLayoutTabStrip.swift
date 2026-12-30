import SwiftUI

/// The shown Space's open tabs across a bar: its saved tabs as icons, then a
/// chip for every other tab, split and folder. They share the bar's room
/// down to a width that still holds a title, and scroll from there, with the
/// shown tab's chip kept in view.
struct MobileLayoutTabStrip: View {
    // MARK: - Static Variables

    private static let spacing: CGFloat = 4
    /// The narrowest a chip with a title gets before the strip scrolls. A
    /// finger scrolls the strip, so its chips stay wider than the core lets a
    /// pointer's get.
    private static let leastChipWidth: CGFloat = 124
    private static let dividerSize = CGSize(width: CrestLayout.hairline, height: 20)

    // MARK: - Variables

    let context: MobileLayoutPieceContext

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            if let space = context.shownSpace {
                if context.spaceAccess.isLocked(space) {
                    MobileLayoutUnlockButton(space: space, showsTitle: true, context: context)
                        .frame(maxWidth: .infinity)
                } else if let list = context.list(of: space) {
                    GeometryReader { proxy in strip(of: list, across: proxy.size.width) }
                        .id(space.id)
                        .transition(.opacity)
                }
            }
        }
        .frame(height: MobileLayoutButtonLook.size.height)
        .animation(CrestMotion.contentState.unlessReducingMotion(reduceMotion), value: context.shownSpace?.id)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Open tabs")
    }

    // MARK: - Actions - Drawing

    private func strip(of list: BrowserSidebarListContext, across width: CGFloat) -> some View {
        let space = list.space
        let saved = space.sidebar.section(.saved).rows
        let current = space.sidebar.section(.current).rows
        let chipWidth = chipWidth(of: current, saved: saved.count, across: width, in: list)
        let shownRowID = context.shownRow(of: saved + current, in: space)?.id
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Self.spacing) {
                    ForEach(saved) { row in
                        MobileLayoutTabChip(row: row, list: list, look: .icon, context: context)
                    }
                    if !saved.isEmpty, !current.isEmpty {
                        Rectangle()
                            .fill(CrestColor.subtleBorder)
                            .frame(width: Self.dividerSize.width, height: Self.dividerSize.height)
                            .accessibilityHidden(true)
                    }
                    ForEach(current) { row in
                        MobileLayoutTabChip(row: row, list: list, look: .titled(chipWidth), context: context)
                            .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
                    }
                }
                .frame(minWidth: width, minHeight: MobileLayoutButtonLook.size.height, alignment: .leading)
                .animation(
                    CrestMotion.collection.unlessReducingMotion(reduceMotion), value: (saved + current).map(\.id))
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .clipShape(.rect(cornerRadius: CrestRadius.control))
            .modifier(BrowserLayoutStripEnds(isAcross: true))
            .task(id: shownRowID) {
                guard let shownRowID else { return }
                withAnimation(CrestMotion.scrollAlignment.unlessReducingMotion(reduceMotion)) {
                    reader.scrollTo(shownRowID)
                }
            }
        }
    }

    // MARK: - Actions - Reading

    /// How wide each chip with a title draws: the share the core gives it of
    /// the room the saved tabs leave, or the least that still reads.
    private func chipWidth(
        of current: [SidebarRow], saved: Int, across width: CGFloat, in list: BrowserSidebarListContext
    ) -> CGFloat {
        let taken = CGFloat(saved) * (MobileLayoutTabChip.height + Self.spacing) + (saved > 0 ? 2 * Self.spacing : 0)
        let entries = Array(repeating: LayoutStripEntry.layoutStripTab(LayoutStripTab()), count: current.count)
        let fit = try? list.browser.core.query(FitOpenTabs(entries: entries, room: Double(max(0, width - taken))))
        return max(Self.leastChipWidth, CGFloat(fit?.share ?? 0))
    }
}
