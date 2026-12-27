import SwiftUI

/// The moving selection behind one Space's whole page, which follows the tab
/// the window shows there across the pinned tabs, the header and the list.
struct MobileSidebarSelectionGlideLayer: View {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    /// Where the selection lies while its row is not whole in view.
    let selection: MobileSidebarListSelection
    /// Whether a page covers the whole sidebar, where a move would not show.
    let isCovered: Bool

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var glide: BrowserSidebarSelectionGlide { selection.glide }
    private var reorderState: BrowserSidebarReorderState { sidebarInteraction.sidebarReorderState }

    /// Whether the page's selection moves.
    private var moves: Bool {
        BrowserDeviceAppearanceStore.shared.animatesTabSelection && !isCovered && context.isCurrentAndUnlocked
            && !reorderState.hasLiftInFlight
    }

    // MARK: - Body

    var body: some View {
        Color.clear
            .overlay {
                if glide.pose != nil {
                    BrowserSidebarSelectionGlideSlice(glide: glide)
                        .onAppear { glide.depart() }
                        .onChange(of: glide.departures) { glide.depart() }
                }
            }
            .onChange(of: context.window.shownTabID(in: context.space.id)) { previous, current in
                follow(from: previous, to: current)
            }
            .onChange(of: reorderState.hasLiftInFlight) { _, isLifting in
                if isLifting { glide.land() }
            }
            .onDisappear { glide.land() }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: - Actions - Following

    /// Moves the selection where both tabs show in the sidebar now, and
    /// otherwise lets the shown one draw it at once.
    ///
    /// A phone's tab viewer zooms the page out of a fully drawn row. A pin
    /// provides only its frame, so the glide can draw its selection throughout.
    private func follow(from previous: UUID?, to current: UUID?) {
        let space = context.space
        glide.forgetHolds(beyond: space.tabs.models.count) { space.shownTab($0) != nil }
        guard let animation = CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion), moves,
            let previous, let current, !showsElsewhere(previous), !showsElsewhere(current),
            let source = stop(leaving: previous), let destination = stop(reaching: current)
        else { return glide.land() }
        glide.move(
            from: source, to: destination,
            destinationDrawsItself: context.capabilities.usesNativeNavigationTransition && !destination.pose.isPinned,
            animation: animation)
    }

    /// Whether the window shows the tab in another Space too, as the Spaces
    /// of a group share their pins, so its tile keeps its selection.
    private func showsElsewhere(_ tabID: UUID) -> Bool {
        context.window.shownTabs.contains { $0.tabID == tabID && $0.spaceID != context.space.id }
    }

    /// Where a glide leaves the tab it goes from, or nil where the sidebar has
    /// none of it.
    private func stop(leaving tabID: UUID) -> BrowserSidebarSelectionGlide.Stop? {
        guard let tab = context.space.shownTab(tabID) else { return nil }
        return tab.placement.isGrid ? tileStop(of: tabID) : selection.stop(leaving: tab)
    }

    /// Where a glide to a tab ends. A tab whose row is out of view has its
    /// place at the list's edge, where the pill then stands for it.
    private func stop(reaching tabID: UUID) -> BrowserSidebarSelectionGlide.Stop? {
        guard let tab = context.space.shownTab(tabID) else { return nil }
        return tab.placement.isGrid ? tileStop(of: tabID) : selection.stop(reaching: tab)
    }

    private func tileStop(of tabID: UUID) -> BrowserSidebarSelectionGlide.Stop? {
        glide.tilePose(of: tabID).map { BrowserSidebarSelectionGlide.Stop(tabID: tabID, pose: $0) }
    }
}
