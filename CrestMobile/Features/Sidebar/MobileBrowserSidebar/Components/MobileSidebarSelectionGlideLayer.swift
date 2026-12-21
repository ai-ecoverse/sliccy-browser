import SwiftUI

/// The moving selection behind one Space's whole page, which follows the tab
/// the window shows there across the pinned tabs, the header and the list.
struct MobileSidebarSelectionGlideLayer: View {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    let glide: BrowserSidebarSelectionGlide
    /// Whether a page covers the whole sidebar, where a move would not show.
    let isCovered: Bool

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSpacePresentation) private var spacePresentation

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
            let source = stop(at: previous), let destination = stop(at: current)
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

    private func stop(at tabID: UUID) -> BrowserSidebarSelectionGlide.Stop? {
        guard let tab = context.space.shownTab(tabID) else { return nil }
        let pose = tab.placement.isGrid ? glide.tilePose(of: tabID) : rowPose(of: tab)
        return pose.map { BrowserSidebarSelectionGlide.Stop(tabID: tabID, pose: $0) }
    }

    /// The surface of the tab's row, or nil where the row is closed away in a
    /// folder or more of it is scrolled out of view than shows.
    private func rowPose(of tab: TabStateModel) -> BrowserSidebarSelectionGlide.Pose? {
        let regionID = glide.scrollRegionID
        guard
            let row = reorderState.registeredFrame(
                of: .tab(tab.id), in: context.assignment, scrollRegionID: regionID),
            let viewport = reorderState.scrollRegionFrame(for: regionID),
            row.intersection(viewport).height > row.height / 2
        else { return nil }
        let appearance = BrowserDeviceAppearanceStore.shared.tabs
        let isSplitMember = tab.splitGroupID != nil
        let separation = BrowserSidebarDensity.current.rowSeparation(hasBorders: appearance.borders == .all)
        let branding = spacePresentation?.branding ?? context.space.settings.look
        return BrowserSidebarSelectionGlide.Pose(
            frame: row.insetBy(
                dx: isSplitMember ? 0 : BrowserSidebarMetrics.layerInset, dy: CGFloat(separation) / 2),
            cornerRadius: BrowserSidebarMetrics.layerCornerRadius(
                depth: folderDepth(of: tab) + (isSplitMember ? 1 : 0)),
            accent: (appearance.color ?? branding.primaryColor).color,
            isPinned: false)
    }

    /// How many folders hold the tab.
    private func folderDepth(of tab: TabStateModel) -> Int {
        var visited: Set<UUID> = []
        var next = tab.folderID
        while let id = next, let folder = context.space.folders.model(id), visited.insert(id).inserted {
            next = folder.parentID
        }
        return visited.count
    }
}
