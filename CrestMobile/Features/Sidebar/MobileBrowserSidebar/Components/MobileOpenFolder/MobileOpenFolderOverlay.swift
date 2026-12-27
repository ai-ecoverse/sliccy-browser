import SwiftUI

/// The tab group that stands open over a sidebar, and the blurred ground it
/// stands on, which covers everything else the sidebar shows and takes its
/// touches.
///
/// A tap beside the group closes it, and so does everything that takes the
/// person elsewhere: another Space, a page, a lock, the Library or a link from
/// another app. While it is mounted, it takes every drag over the sidebar, so
/// a drag that closes the group never changes hands.
struct MobileOpenFolderOverlay: View {
    // MARK: - Types

    /// What a closed group waits for before it is let go.
    private struct Ending: Equatable {
        let hasClosed: Bool
        let isCarrying: Bool
    }

    // MARK: - Static Variables

    /// How far a finger goes sideways beside the group to step to the next
    /// Space.
    private static let stepDistance: CGFloat = 60
    /// How wide the ground's edge is where the sidebar ends without one.
    private static let softEdge: CGFloat = 20
    /// How long a page takes to cover the list. The group stays under it until
    /// then, since the page grows out of its tab's card.
    private static let pageCoverDuration = Duration.milliseconds(600)
    /// How long the system goes on with a drop after it has landed.
    private static let dropEnding = Duration.seconds(1)

    // MARK: - Variables

    let configuration: MobileBrowserSidebarContentConfiguration

    @Environment(MobileOpenFolder.self) private var openFolder
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.browserSidebarEdge) private var layoutSidebarEdge
    @Environment(\.mobileCardsHalf) private var cardsHalf
    /// The part of the window the group and its ground cover.
    @State private var coveredFrame = CGRect.zero
    /// Whether a drag went on after the group had closed around it.
    @State private var wasLeftByDrag = false

    private var browser: BrowserStore { configuration.context.browser }
    private var reorderState: BrowserSidebarReorderState { sidebarInteraction.sidebarReorderState }

    // MARK: - Actions - Presentation

    var body: some View {
        ZStack {
            if let opening = openFolder.opening {
                ground
                    .opacity(openFolder.isOpen ? 1 : 0)
                    .transition(.opacity)
                MobileOpenFolderPanel(opening: opening, context: context(of: opening))
                    .id(opening.id)
                    // A group that has closed around a drag is still there, out
                    // of sight, and no other drag may start from its cards.
                    .environment(\.browserDragSourcesAreCovered, !openFolder.isOpen)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                closeKey
                dropTarget(over: opening)
                    .transition(.identity)
            }
        }
        .modifier(MobileOpenFolderDismissals(configuration: configuration, openFolder: openFolder))
        .task(id: configuration.listIsOnScreen) { await pageDidCover() }
        .task(id: Ending(hasClosed: openFolder.hasClosed, isCarrying: reorderState.hasLiftInFlight)) {
            await letGo()
        }
    }

    /// What lies between the group and everything under it: the system's thin
    /// material and a slight shade, in the Space's own scheme. A docked
    /// sidebar has no edge toward the page, so the ground fades out there.
    private var ground: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .overlay { Color.black.opacity(CrestOpacity.scrim) }
            .mask { groundEdges }
            .contentShape(.rect)
            .onTapGesture { openFolder.close() }
            .gesture(DragGesture().onEnded(stepSpace))
            .allowsHitTesting(openFolder.isOpen)
            .accessibilityHidden(true)
            .ignoresSafeArea()
    }

    /// The ground's edges, soft toward the page: beside the sidebar, or above
    /// it in a window that stands like a laptop.
    private var groundEdges: some View {
        let edge = configuration.sidebarIsDocked && !configuration.showsPageBackdrop ? Self.softEdge : 0
        let standsBelowPage = cardsHalf?.standsBelowPage == true
        let sidebarEdge =
            layoutSidebarEdge
            ?? BrowserChromeAppearance.sidebarEdge(
                onRight: BrowserDeviceAppearanceStore.shared.sidebarOnRight, in: layoutDirection)
        return VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: standsBelowPage ? edge : 0)
            HStack(spacing: 0) {
                pageEdge(towards: .leading)
                    .frame(width: !standsBelowPage && sidebarEdge == .trailing ? edge : 0)
                Color.black
                pageEdge(towards: .trailing)
                    .frame(width: !standsBelowPage && sidebarEdge == .leading ? edge : 0)
            }
        }
    }

    private func pageEdge(towards edge: HorizontalEdge) -> some View {
        LinearGradient(
            colors: edge == .leading ? [.clear, .black] : [.black, .clear], startPoint: .leading, endPoint: .trailing
        )
        .flipsForRightToLeftLayoutDirection(true)
    }

    /// Escape on a hardware keyboard closes the group, or first ends an edit of
    /// a name in it, which the field does itself.
    private var closeKey: some View {
        Button("Close") { openFolder.close() }
            .keyboardShortcut(.cancelAction)
            .disabled(!openFolder.isOpen || sidebarInteraction.isNamingRow)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }

    /// Takes every drag over the sidebar while the group is mounted.
    private func dropTarget(over opening: MobileOpenFolder.Opening) -> some View {
        BrowserMobileReorderDropTarget(
            reorder: BrowserSidebarReorderContext(
                browser: browser, spaceAccess: configuration.context.spaceAccess, state: reorderState),
            origin: coveredFrame.origin
        )
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
        } action: { frame in
            coveredFrame = frame
            coverLists(with: opening)
        }
        // A group that opens in another's place covers the lists too.
        .onChange(of: opening.id) { coverLists(with: opening) }
        .allowsHitTesting(reorderState.hasLiftInFlight)
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }

    /// What the cards of `opening` act through. Where the page stands beside
    /// the list, opening a tab closes the group, which nothing covers there.
    private func context(of opening: MobileOpenFolder.Opening) -> BrowserSidebarListContext {
        var context = opening.origin.context
        guard !context.capabilities.usesNativeNavigationTransition else { return context }
        context.select = { [openFolder, select = context.select] tabID in
            select(tabID)
            openFolder.close()
        }
        return context
    }

    // MARK: - Actions - Covering

    /// Keeps a drag from aiming at anything under the group and its ground.
    private func coverLists(with opening: MobileOpenFolder.Opening) {
        guard openFolder.isOpen else { return }
        reorderState.geometry.register(cover: coveredFrame, for: opening.list.scrollRegionID)
    }

    // MARK: - Actions - Closing

    /// Goes on to the Space beside this one, which closes the group, once a
    /// finger has gone far enough sideways beside it.
    private func stepSpace(_ drag: DragGesture.Value) {
        let distance = layoutDirection.semanticHorizontalTranslation(drag.translation.width)
        guard abs(distance) >= Self.stepDistance, abs(distance) > abs(drag.translation.height) else { return }
        let spaces = configuration.context.availableSpaces
        guard let index = spaces.firstIndex(where: { $0.id == browser.selectedSpaceID }) else { return }
        let next = distance < 0 ? index + 1 : index - 1
        guard spaces.indices.contains(next) else { return }
        configuration.context.selectSpace(spaces[next].id)
    }

    /// Takes the group down once a page has covered it, or the sidebar is
    /// away. A page that closes again before then finds the group as it was.
    private func pageDidCover() async {
        guard !configuration.listIsOnScreen, openFolder.isOpen else { return }
        try? await Task.sleep(for: Self.pageCoverDuration)
        guard !Task.isCancelled else { return }
        openFolder.dismiss()
    }

    /// Lets go of a closed group, but not while a drag that started in it is
    /// under way or its drop is still landing.
    private func letGo() async {
        guard openFolder.hasClosed else {
            wasLeftByDrag = false
            return
        }
        guard !reorderState.hasLiftInFlight else {
            wasLeftByDrag = true
            return
        }
        if wasLeftByDrag {
            try? await Task.sleep(for: Self.dropEnding)
            guard !Task.isCancelled else { return }
        }
        openFolder.forget()
    }
}

/// Closes an open tab group as the person goes elsewhere.
private struct MobileOpenFolderDismissals: ViewModifier {
    // MARK: - Variables

    let configuration: MobileBrowserSidebarContentConfiguration
    let openFolder: MobileOpenFolder

    @Environment(\.mobileSideArrangement) private var arrangement

    private var context: BrowserSidebarContext { configuration.context }
    private var isArranging: Bool { arrangement?.pieces.isArranging == true }

    private var isLocked: Bool {
        openFolder.opening.map { context.spaceAccess.isLocked($0.origin.context.space) } ?? false
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onChange(of: context.browser.selectedSpaceID) { openFolder.close(returningToCard: false) }
            .onChange(of: isLocked) { _, isLocked in
                if isLocked { openFolder.dismiss() }
            }
            .onChange(of: context.utilityPresentation.surface != nil) { _, showsUtility in
                if showsUtility { openFolder.close(returningToCard: false) }
            }
            .onChange(of: BrowserDeviceAppearanceStore.shared.openTabsLook) {
                openFolder.close(returningToCard: false)
            }
            .onChange(of: isArranging) { _, isArranging in
                if isArranging { openFolder.close(returningToCard: false) }
            }
            .onChange(of: context.browser.shownTab?.id) { previous, _ in shownTabDidChange(from: previous) }
            .onDisappear {
                openFolder.dismiss()
                openFolder.forget()
            }
    }

    // MARK: - Actions - Closing

    /// Closes the group as another tab's page comes up beside the list. A page
    /// that comes over the list keeps the group until it has covered it, and a
    /// tab closed from inside the group leaves the group open.
    private func shownTabDidChange(from previous: UUID?) {
        guard !context.capabilities.usesNativeNavigationTransition, let opening = openFolder.opening else { return }
        guard previous.map({ opening.origin.context.space.shownTab($0) != nil }) ?? true else { return }
        openFolder.close()
    }
}
