import SwiftUI

struct SpaceSidebarContent: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    let space: SpaceModel
    let browser: BrowserStore
    let pages: BrowserPagePool
    let spaceAccess: BrowserSpaceAccessController
    let capabilities: BrowserInteractionCapabilities
    let openNewTab: () -> Void
    let showHistory: () -> Void
    let commandSurfaceNamespace: Namespace.ID
    let tabPromotionNamespace: Namespace.ID
    let editSpace: () -> Void
    let createSpace: (() -> Void)?
    let utilitySurface: BrowserUtilitySurface?
    @Binding var utilitySearchText: String
    let downloadCenter: BrowserDownloadCenter
    let utilityActions: BrowserUtilityListActions
    let dismissUtilityOnBlankSpace: () -> Void
    let chooseUtilitySurface: (BrowserUtilitySurface) -> Void
    let openLibraryPage: (BrowserLibraryPage) -> Void
    var utilitySearchFocusRequest = 0
    var consumeUtilitySearchFocusRequest: @MainActor (Int, BrowserUtilitySurface) -> Bool = { _, _ in false }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSpaceActsAsShown) private var actsAsShown
    @Environment(\.layoutDirection) private var layoutDirection
    /// What slides the page the strip lies on, where the Space pager hosts it.
    @Environment(\.spacePageSlide) private var pageSlide
    /// The Space's own pieces a customized layout shows here; nil is today's
    /// sidebar.
    @Environment(\.browserLayoutSpaceParts) private var layoutParts
    /// How far the strip has moved from the tabs to the Library: 0 shows the
    /// tabs, 1 the Library.
    @State private var libraryProgress: CGFloat = 0
    /// The Library the strip holds, kept while it slides away.
    @State private var shownSurface: BrowserUtilitySurface?
    /// Whether the strip holds the tabs, which it lets go once the Library
    /// covers them.
    @State private var holdsBrowsing = true
    /// The slide that waits for the pane it brings in to appear, true toward
    /// the Library: a pane moves only once it stands at its starting place.
    @State private var pendingSlide: Bool?
    /// Whether the page has laid its strip out once. Until then the strip
    /// holds only the pane the Space shows, so a page built while the
    /// Library is open, as a Space slides in, builds no tabs it would hide.
    @State private var isStripSettled = false
    /// How many slides the strip has begun, so one that ends lets go of the
    /// pane it left only if no other has begun since.
    @State private var slideCount = 0

    private var stripProgress: CGFloat {
        isStripSettled ? libraryProgress : utilitySurface == nil ? 0 : 1
    }

    private var stripHoldsBrowsing: Bool {
        isStripSettled ? holdsBrowsing : utilitySurface == nil
    }

    private var stripSurface: BrowserUtilitySurface? {
        isStripSettled ? (utilitySurface ?? shownSurface) : utilitySurface
    }

    var body: some View {
        // The tabs and the Library lie side by side on one strip that slides
        // as the Space pager moves pages: the Library in from the far edge,
        // the tabs out toward the near one.
        SpaceSidebarStrip(progress: stripProgress) {
            if stripHoldsBrowsing {
                browsingContent
                    .layoutValue(key: SpaceSidebarStripLane.self, value: 0)
                    .onAppear(perform: startPendingSlide)
            }
            if let stripSurface {
                utilityContent(stripSurface)
                    .layoutValue(key: SpaceSidebarStripLane.self, value: 1)
                    .onAppear(perform: startPendingSlide)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear(perform: settleStrip)
        .onChange(of: utilitySurface) { previous, surface in
            let opens = previous == nil && surface != nil
            let closes = previous != nil && surface == nil
            // The pane the strip slides toward, if the strip still holds it.
            let holdsDestination = opens ? shownSurface != nil : holdsBrowsing
            if let surface { shownSurface = surface }
            guard opens || closes else { return }
            // A Space beside the shown one is not in view to slide: it lies
            // where its lists stand, ready for a swipe to it.
            guard browser.selectedSpaceID == space.id else {
                pendingSlide = nil
                settleStrip()
                return
            }
            // The utility surface replaces every browsing input host.
            if opens { sidebarInteraction.cancel() }
            if holdsDestination {
                slideStrip(toLibrary: opens)
            } else {
                holdsBrowsing = true
                pendingSlide = opens
            }
        }
    }

    private var browsingContent: some View {
        // The Space's sections stand one under the other.
        VStack(spacing: 0) {
            SpaceSidebarBrowsingContent(
                space: space,
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                capabilities: capabilities,
                isSavedTabsExpanded: savedTabsExpansionBinding,
                toggleSavedTabs: toggleSavedTabs,
                openNewTab: openNewTab,
                beginCreatingFolder: beginCreatingFolder,
                showHistory: showHistory,
                tabPromotionNamespace: tabPromotionNamespace,
                editSpace: editSpace,
                createSpace: createSpace
            )
        }
        .backgroundPreferenceValue(BrowserSidebarTileUnderlay.self) { tiles in
            BrowserSidebarTileUnderlay.backgrounds(tiles, reading: layoutDirection, reduceMotion: reduceMotion)
        }
        .allowsHitTesting(utilitySurface == nil)
    }

    private func utilityContent(_ surface: BrowserUtilitySurface) -> some View {
        SpaceSidebarUtilityContent(
            surface: surface,
            space: space,
            browser: browser,
            favicons: browser.core.state.favicons,
            searchText: $utilitySearchText,
            commandSurfaceNamespace: commandSurfaceNamespace,
            downloads: downloadCenter.items(for: space.profileID),
            actions: utilityActions,
            dismissOnBlankSpace: dismissUtilityOnBlankSpace,
            chooseSurface: chooseUtilitySurface,
            openPage: openLibraryPage,
            // The layout's field turns into the Library's search where it
            // stands in the Library's side; elsewhere, and in the Space
            // manager's cards, which hold no field, the Library searches in
            // its own pane.
            showsSearch: layoutParts.map { !$0.fieldSearches } ?? true,
            searchFocusRequest: utilitySearchFocusRequest,
            consumeSearchFocusRequest: consumeUtilitySearchFocusRequest
        )
        .allowsHitTesting(utilitySurface != nil)
    }

    // MARK: - Actions - Sliding

    /// Lays the strip where the Space's lists stand, without moving it.
    private func settleStrip() {
        isStripSettled = true
        shownSurface = utilitySurface
        libraryProgress = utilitySurface == nil ? 0 : 1
        holdsBrowsing = utilitySurface == nil
    }

    /// Starts the slide that waited for its pane to appear.
    private func startPendingSlide() {
        guard let toLibrary = pendingSlide else { return }
        pendingSlide = nil
        slideStrip(toLibrary: toLibrary)
    }

    /// Slides the strip to the Library or back to the tabs, holding both
    /// while it moves and letting go of the one it leaves once it is still.
    private func slideStrip(toLibrary: Bool) {
        let destination: CGFloat = toLibrary ? 1 : 0
        holdsBrowsing = true
        guard let pageSlide, !reduceMotion else {
            withAnimation(CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion)) {
                libraryProgress = destination
            } completion: {
                finishSlide(toLibrary: toLibrary)
            }
            return
        }
        // The strip takes its new place at once, and the page slides there on
        // its host's layer, so SwiftUI lays nothing out while it moves.
        let travel = destination - libraryProgress
        withTransaction(\.animation, nil) {
            libraryProgress = destination
        }
        let spring = CrestMotion.spaceSwipeSpring
        pageSlide.slide(from: layoutDirection == .rightToLeft ? -travel : travel, along: spring)
        slideCount += 1
        let slide = slideCount
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(spring.settlingDuration))
            guard slideCount == slide else { return }
            finishSlide(toLibrary: toLibrary)
        }
    }

    /// Lets go of the pane the strip left once it is still there.
    private func finishSlide(toLibrary: Bool) {
        // A slide the other way may have begun since.
        guard libraryProgress == (toLibrary ? 1 : 0) else { return }
        if toLibrary {
            holdsBrowsing = false
        } else {
            shownSurface = nil
        }
    }

    private func beginCreatingFolder() {
        guard isCurrentAndUnlocked,
            let folderID = browser.addFolder(matching: assignment)
        else { return }
        browser.setSavedTabsExpanded(true, matching: assignment)
        sidebarInteraction.editingFolderRequest = BrowserFolderRuntimeAssignment(
            folderID: folderID,
            spaceID: assignment.spaceID,
            profileID: assignment.profileID
        )
    }

    private var savedTabsExpansionBinding: Binding<Bool> {
        Binding {
            space.settings.isSavedTabsExpanded
        } set: { isExpanded in
            guard isCurrentAndUnlocked else { return }
            browser.setSavedTabsExpanded(isExpanded, matching: assignment)
        }
    }

    private func toggleSavedTabs() {
        guard let liveSpace = actingSpace else { return }
        browser.setSavedTabsExpanded(!liveSpace.settings.isSavedTabsExpanded, matching: assignment)
    }

    private var assignment: BrowserSpaceRuntimeAssignment {
        BrowserSpaceRuntimeAssignment(space: space)
    }

    private var isCurrentAndUnlocked: Bool {
        actingSpace != nil
    }

    /// The Space this page acts on: the one the window shows, or the page's
    /// own when it stands for it as if shown.
    private var actingSpace: SpaceModel? {
        actsAsShown
            ? browser.unlockedSpace(matching: assignment, accessController: spaceAccess)
            : browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess)
    }
}

/// Lays the sidebar's tabs and Library side by side, each as wide as the
/// strip, `progress` of the way from the tabs to the Library. It places the
/// panes from this pass's bounds, so the list's own scroll view moves with
/// them frame by frame and no measured width feeds back into the layout.
private struct SpaceSidebarStrip: Layout {
    nonisolated var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // Asked for the height it needs, as the layout editor's pictures of
        // one piece ask, the strip is as tall as its tallest pane.
        guard proposal.height == nil else { return proposal.replacingUnspecifiedDimensions() }
        let lane = ProposedViewSize(width: proposal.width, height: nil)
        let height = subviews.map { $0.sizeThatFits(lane).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 10, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let lane = subview[SpaceSidebarStripLane.self]
            subview.place(
                at: CGPoint(x: bounds.minX + (lane - progress) * bounds.width, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(bounds.size)
            )
        }
    }
}

/// A pane's place on the sidebar's strip: 0 for the tabs, 1 for the Library.
private struct SpaceSidebarStripLane: LayoutValueKey {
    static let defaultValue: CGFloat = 0
}
