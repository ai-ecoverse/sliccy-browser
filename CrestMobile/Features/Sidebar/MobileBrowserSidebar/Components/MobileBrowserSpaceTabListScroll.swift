import SwiftUI

/// The compact shell's scrolling chrome around the shared tab list.
///
/// What belongs to this shell rather than to the list is that it follows the
/// tab the window shows, which `MobileSidebarListFollower` does: the list opens
/// with that tab's row in the middle, so the row is laid out with a real
/// resting frame before the page it shows grows out of it or shrinks back into
/// it, and a tab that opens or takes its place comes into view.
///
/// The list's sections are stacked as they are: each makes its own tab rows
/// lazily, and a lazy stack around them would size every section from an
/// estimate, which with the section's own lazy rows inside could keep the
/// sidebar's layout from ever settling. The stack keeps each section at its
/// own height, so the room left below them goes to the empty area and never to
/// a row that can stretch.
struct MobileBrowserSpaceTabListScroll<Content: View>: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let context: BrowserSidebarListContext
    /// Where the list sits and how far it has scrolled, and what moves it.
    /// Both change on every scroll frame and never rebuild this view.
    let follower: MobileSidebarListFollower
    /// Whether the person sees the list, or would with its Space shown.
    let listIsOnScreen: Bool
    /// Whether the list ends where its section does, as it does while the
    /// window is being arranged, instead of running on under what stands below.
    let endsWithSection: Bool
    let openNewTab: () -> Void
    /// Whether rows have scrolled under what stands over the list.
    @Binding var runsUnderHead: Bool
    @ViewBuilder let content: () -> Content

    @Environment(\.openTabsLook) private var openTabsLook
    @Environment(\.mobileFoldShowsCards) private var foldShowsCards
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    /// Which of the follower's lists this is.
    @State private var listID = UUID()

    private var scrollRegionID: UUID { follower.glide.scrollRegionID }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    content()
                }
                .padding(.bottom, CrestSpacing.small)
                .sidebarRemainderBackground(viewportHeight: geometry.size.height) {
                    Color.clear
                        .contentShape(.rect)
                        .modifier(
                            BrowserSidebarEmptySpaceNewTabGesture(
                                tabActions: context.tabActions,
                                openNewTab: openNewTab
                            )
                        )
                        .accessibilityHidden(true)
                }
                .coordinateSpace(BrowserSidebarReorderSpace.scrollContent)
                .environment(\.browserSidebarScrollContentSpace, BrowserSidebarReorderSpace.scrollContent)
                // Only what the list holds stands as cards. The pill over it
                // stays a row.
                .environment(\.browserOpenTabsCards, cards(in: geometry.size))
            }
            .environment(\.browserSidebarScrollRegionID, scrollRegionID)
            // The one place that takes a scroll frame, so what follows the list
            // takes it in order. None of it scrolls the list from in here.
            .onScrollGeometryChange(for: MobileSidebarListState.Metrics.self) {
                MobileSidebarListState.Metrics($0)
            } action: { _, metrics in
                follower.listDidScroll(to: metrics, in: sidebarInteraction, as: listID)
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 1
            } action: { _, isScrolled in
                runsUnderHead = isScrolled
            }
            .background {
                Color.clear
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
                    } action: { frame in
                        follower.listDidMove(to: frame, in: sidebarInteraction, as: listID)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            // Named before the list follows its shown tab, so the pill that
            // brings that tab back keeps its own label and identifier.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Saved and current tabs")
            .accessibilityIdentifier(
                BrowserSpaceAccessibilityID.tabs(context.space.id)
            )
            .modifier(SidebarScrollAffordance())
            // A line of cards that fits leaves nothing to scroll down to, and a
            // drag up on a card is a flick.
            .scrollBounceBehavior(openTabsLook.movesSideways ? .basedOnSize : .automatic)
            .modifier(
                MobileSidebarListFollowing(
                    context: context, follower: follower, listID: listID, listIsOnScreen: listIsOnScreen)
            )
            .scrollClipDisabled(
                sidebarInteraction.isFlickingCard
                    || !BrowserSidebarReorderVisuals.clipsScrollableRegion(
                        clipsWhenIdle: BrowserSidebarReorderVisuals.clipsScrollableRegionWhenIdle,
                        isDragging: sidebarInteraction.sidebarReorderState.isDragging
                    )
            )
            .mask { reach(beyond: geometry.safeAreaInsets) }
            .simultaneousGesture(
                TapGesture().onEnded {
                    BrowserAddressFocusDismissal.dismiss()
                    sidebarInteraction.forgetRowMenu()
                }
            )
            #if !os(visionOS)
                .gesture(
                    MobileTabPickSweep(
                        list: context, reorderState: sidebarInteraction.sidebarReorderState,
                        scrollRegionID: scrollRegionID, width: geometry.size.width,
                        layoutDirection: layoutDirection, isEnabled: context.isPicking))
            #endif
        }
    }

    // MARK: - Actions - Reach

    /// What shows of the list: all of it down to the window's foot, under the
    /// controls there, or to the round corners of its section, and upward
    /// until it has faded out behind the Space's name, so nothing of it crowds
    /// the name or lies behind the pinned tabs.
    private func reach(beyond insets: EdgeInsets) -> some View {
        let fade = min(MobileListHeadBlur.reach, insets.top)
        return VStack(spacing: 0) {
            LinearGradient(
                stops: [.init(color: .clear, location: 0.5), .init(color: .black, location: 1)], startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: fade + MobileListHeadBlur.foot)
            UnevenRoundedRectangle(
                bottomLeadingRadius: endsWithSection ? MobileLayoutPieceEditing.cornerRadius : 0,
                bottomTrailingRadius: endsWithSection ? MobileLayoutPieceEditing.cornerRadius : 0,
                style: .continuous)
        }
        .padding(.top, -fade)
        .padding(.bottom, endsWithSection ? 0 : -insets.bottom)
    }

    // MARK: - Actions - Cards

    /// How the open tabs stand as cards in a list of `size`, or nil for rows.
    /// The Space's page hands down the look, and this the room: a phone, an
    /// open Duo and a narrow iPad sidebar all take what fits.
    private func cards(in size: CGSize) -> BrowserOpenTabsCards? {
        let appearance = BrowserDeviceAppearanceStore.shared
        let rowHeight = context.capabilities.tabRowHeight(
            tabScale: appearance.tabSize, dynamicTypeSize: dynamicTypeSize)
        // One line of cards leaves room for the New Tab row alone, so it fills
        // the list while the saved tabs are collapsed. Open, they push it
        // down whole, and the list scrolls to it.
        let separation = BrowserSidebarDensity.current.rowSeparation(
            hasBorders: appearance.tabs.borders.bordersEveryTab)
        return BrowserOpenTabsCards(
            look: openTabsLook, room: size, headHeight: rowHeight,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize, heightAbove: rowHeight + separation,
            isHalfFolded: foldShowsCards)
    }
}
