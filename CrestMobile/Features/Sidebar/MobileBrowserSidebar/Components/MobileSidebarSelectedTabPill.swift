import SwiftUI

/// The selection over the list while the shown tab's row is not whole in view:
/// the row as it gathers into its favicon at the edge it leaves by, and the
/// pill there that brings the row back.
///
/// Only this leaf reads where the selection lies, so a scroll frame redraws it
/// and never the list. A selection that glides from tab to tab draws itself
/// behind the page, and this then draws nothing.
struct MobileSidebarSelectedTabPill: View {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    let selection: MobileSidebarListSelection
    let accent: Color
    let press: () -> Void

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let seat = selection.seat, selection.glide.pose == nil, let tab = context.space.shownTab(seat.row.tabID)
            {
                MobileSidebarSelectedTabSurface(
                    context: context, tab: tab, seat: seat, pill: selection.pill, accent: accent, press: press
                )
                .offset(y: selection.shift)
                .onAppear { selection.depart() }
                .onChange(of: selection.departures) { selection.depart() }
                .transition(seat.standsForCard ? .opacity : .identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A selection that sets out from a row past the edge shows no sooner
        // than it comes into the list, but for the room its shadow takes.
        .clipShape(Rectangle().inset(by: -SidebarListSelectorPose.Pill.margin))
    }
}

/// The selection's surface at one seat, with what it carries and answers.
private struct MobileSidebarSelectedTabSurface: View {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    let tab: TabStateModel
    let seat: MobileSidebarListSelection.Seat
    let pill: SidebarListSelectorPose.Pill
    let accent: Color
    let press: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pose: SidebarListSelectorPose { seat.pose }
    private var isPressable: Bool { pose.collapse >= SidebarListSelectorPose.pressableCollapse }

    // MARK: - Body

    var body: some View {
        picture
            .frame(width: pose.frame.width, height: pose.frame.height, alignment: .leading)
            .mask(alignment: .leading) { shownContent }
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: BrowserDeviceAppearanceStore.shared.tabs, accent: accent, isPinned: false,
                    isSelected: true, isHovering: false, cornerRadius: pose.cornerRadius)
            )
            .allowsHitTesting(false)
            .overlay(alignment: .leading) { pressTarget }
            .environment(\.layoutDirection, layoutDirection)
            // Frames are physical, and offsets follow the layout direction.
            .offset(x: pose.frame.minX, y: pose.frame.minY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .environment(\.layoutDirection, .leftToRight)
    }

    /// The row as its list draws it, with its favicon where the selection
    /// holds it.
    private var picture: some View {
        MobileSidebarSelectedTabPicture(tab: tab, context: context, row: seat.row)
            .equatable()
            .frame(width: seat.row.surfaceWidth)
            .offset(x: pose.contentOffset(ofLead: seat.row.iconLead))
    }

    /// All of the row while the selection lies over it, and only its favicon
    /// in the pill, with a soft end that never reaches into the favicon.
    private var shownContent: some View {
        let end = pose.contentEnd(into: pill)
        let fade = min(SidebarListSelectorPose.fadeWidth, max(0, end - pose.lead - pill.iconSize))
        return HStack(spacing: 0) {
            Rectangle().frame(width: max(0, end - fade))
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: fade)
                .flipsForRightToLeftLayoutDirection(true)
        }
    }

    private var pressTarget: some View {
        SidebarListSelectorPress(
            pill: pill, edge: seat.edge, turns: !reduceMotion,
            hitOutset: max(0, (CrestLayout.minimumHitTarget - pill.size.height) / 2), press: press
        )
        .opacity(pose.arrowOpacity)
        .offset(x: pose.lead - pill.inset)
        .allowsHitTesting(isPressable)
        .accessibilityHidden(!isPressable)
    }
}

/// The picture of the shown tab's row, drawn again only where the row is.
private struct MobileSidebarSelectedTabPicture: View {
    // MARK: - Variables

    let tab: TabStateModel
    let context: BrowserSidebarListContext
    let row: MobileSidebarSelectedRow

    // MARK: - Body

    var body: some View {
        BrowserSidebarTabRowPicture(
            tab: tab, context: context, isSplitGroupMember: row.isSplitMember, splitShare: row.splitShare
        )
        .environment(\.sidebarLayerDepth, row.layerDepth)
        .environment(\.sidebarRowContentIndent, row.contentIndent)
        // The glide keeps the row itself empty while the selection carries
        // this picture of it.
        .environment(\.browserSidebarSelectionGlide, nil)
    }
}

extension MobileSidebarSelectedTabPicture: @MainActor Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.tab === rhs.tab && lhs.context == rhs.context && lhs.row == rhs.row
    }
}
