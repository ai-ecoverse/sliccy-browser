import SwiftUI

/// Has a Space's tab list follow the tab the window shows, and lays the pill
/// that tab leaves behind over the list's edge.
///
/// It goes around the list's scroll view after the list has its accessibility
/// name, so that the pill keeps its own.
struct MobileSidebarListFollowing: ViewModifier {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    @Bindable var follower: MobileSidebarListFollower
    /// Which of the follower's lists this is.
    let listID: UUID
    let listIsOnScreen: Bool

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.browserTabPreviewState) private var previewOverride
    @Environment(\.sidebarSpacePresentation) private var spacePresentation
    @Environment(\.openTabsLook) private var openTabsLook
    @Environment(\.mobileCardsHalf) private var cardsHalf
    @Environment(\.mobileFoldShowsCards) private var foldShowsCards
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The shown tab, or nil where the Space's sidebar has none.
    private var shownTab: TabStateModel? {
        context.window.shownTabID(in: context.space.id).flatMap(context.space.shownTab)
    }

    private var accent: Color {
        let ownAccent = spacePresentation?.accent ?? context.space.settings.paint.primary
        return (BrowserDeviceAppearanceStore.shared.tabs.color ?? ownAccent).color
    }

    private var scene: MobileSidebarListState.Scene {
        let shownTab = shownTab
        return MobileSidebarListState.Scene(
            listIsOnScreen: listIsOnScreen,
            isShown: listIsOnScreen && context.window.shownSpaceID == context.space.id,
            shownTabID: shownTab?.id,
            shownTabHasRow: shownTab.map { MobileSidebarListState.hasRow($0) } ?? false,
            showsSavedTabs: context.showsSavedTabs,
            openTabsLook: openTabsLook,
            isHalfFolded: foldShowsCards,
            cardsHalf: cardsHalf,
            // A list over a page keeps the cards of its own rows.
            isWorkedIn: sidebarInteraction.isWorkedInByTouch || previewOverride?.shown?.isHeldByTouch == true,
            revealRequest: sidebarInteraction.revealRequest,
            accent: accent,
            reducesMotion: reduceMotion)
    }

    // MARK: - Body

    func body(content: Content) -> some View {
        let scene = scene
        content
            .scrollPosition($follower.position)
            .onScrollPhaseChange { _, phase in follower.phaseDidChange(to: phase, as: listID) }
            .onAppear {
                follower.open(
                    context.space, in: sidebarInteraction, capabilities: context.capabilities, scene: scene,
                    as: listID)
            }
            .onChange(of: scene) { _, scene in follower.sceneDidChange(to: scene, as: listID) }
            .onDisappear { follower.close(listID) }
            .overlay {
                MobileSidebarSelectedTabPill(
                    context: context, selection: follower.selection, accent: accent, press: showSelectedTab)
            }
    }

    // MARK: - Actions - Showing

    /// Brings the shown tab's row to the middle, and opens the saved tabs
    /// first where they are folded over it.
    private func showSelectedTab() {
        guard context.isCurrentAndUnlocked else { return }
        BrowserAddressFocusDismissal.dismiss()
        if shownTab?.placement.isCollapsible == true, !context.showsSavedTabs {
            withAnimation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion)) {
                _ = context.browser.setSavedTabsExpanded(true, matching: context.assignment)
            }
        }
        follower.pillWasPressed()
    }
}
