import SwiftUI

/// An open tab group: its name and menu, and under them a panel of glass in
/// the group's color with its tabs as cards. It grows out of the group's card
/// and goes back into it, wherever the card stands by then, and fades in place
/// where there is no card to go to or the system asks to reduce motion.
///
/// The panel is laid out in its place from the start. Only what is drawn
/// travels, so a drag and VoiceOver find every card where it comes to rest.
struct MobileOpenFolderPanel: View {
    // MARK: - Static Variables

    /// How far the group has opened as its panel stands in for the plate it
    /// grows out of.
    private static let panelShownAt: CGFloat = 0.08
    /// How far it has opened as its name begins to show.
    private static let headingHiddenAt: CGFloat = 0.5
    /// How far outside the panel a card on its way out of the group shows.
    private static let openReach: CGFloat = 4000

    // MARK: - Variables

    let opening: MobileOpenFolder.Opening
    /// What the cards act through.
    let context: BrowserSidebarListContext

    @Environment(MobileOpenFolder.self) private var openFolder
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mobileFoldShowsCards) private var foldShowsCards
    /// The room the name takes, which grows with the person's text size.
    @ScaledMetric(relativeTo: .title) private var headingHeight: CGFloat = CrestLayout.minimumHitTarget
    /// Whether the panel has left the group's card, which it does once it has
    /// been drawn there.
    @State private var hasLeftCard = false
    /// Whether the panel has come to rest, and cuts what it scrolls away.
    @State private var isSettled = false
    @State private var restObserver: UUID?

    private var folder: FolderStateModel { opening.origin.folder }
    private var reorderState: BrowserSidebarReorderState { sidebarInteraction.sidebarReorderState }
    private var flickReach: CGFloat { sidebarInteraction.isFlickingCard ? Self.openReach : 0 }
    /// Whether the group is open and its panel in its place, or on the way.
    private var isShown: Bool { hasLeftCard && openFolder.isOpen }

    /// Whether the group is still among its Space's open tabs, rather than
    /// deleted or saved.
    private var isListed: Bool { context.space.folders.contains(folder.id) && !folder.location.isDurable }

    /// What the group holds, in order. Its cards stand in no other, so none is
    /// stepped in for the folders around it.
    private var items: [BrowserSidebarListItem] {
        guard context.space.folders.contains(folder.id) else { return [] }
        return BrowserSidebarListItem.items(of: context.space.sidebar.inside(folder.id), in: context.space).map {
            BrowserSidebarListItem(id: $0.id, content: $0.content, depth: 0)
        }
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let items = items
        GeometryReader { room in
            let layout = MobileOpenFolderLayout(
                room: room.size, itemCount: items.count, folderCard: opening.origin.card,
                headHeight: context.capabilities.tabRowHeight(
                    tabScale: BrowserDeviceAppearanceStore.shared.tabSize, dynamicTypeSize: dynamicTypeSize),
                headingHeight: headingHeight, isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
                isHalfFolded: foldShowsCards)
            if let layout {
                parts(items, in: layout, through: passage(in: room.frame(in: .global)))
            }
        }
        .allowsHitTesting(openFolder.isOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(folder.shownTitle)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { openFolder.close() }
        .accessibilityHidden(!openFolder.isOpen)
        .task { leaveCard() }
        .task(id: openFolder.isOpen) {
            // After the cards have taken themselves out, so none of them lays
            // itself out for a drag again once the group has closed.
            if !openFolder.isOpen { reorderState.geometry.removeScrollRegion(for: opening.list.scrollRegionID) }
        }
        .onChange(of: items.isEmpty) { _, isEmpty in
            if isEmpty { openFolder.close() }
        }
        .onChange(of: isListed) { _, isListed in
            if !isListed { openFolder.close() }
        }
        .onAppear(perform: watchDrag)
        .onDisappear(perform: stopWatching)
    }

    @ViewBuilder
    private func parts(
        _ items: [BrowserSidebarListItem], in layout: MobileOpenFolderLayout,
        through passage: MobileOpenFolderPassage?
    ) -> some View {
        let plate = isShown ? layout.panel : passage?.panel ?? layout.panel
        let cornerRadius =
            isShown || passage == nil ? MobileOpenFolderLayout.cornerRadius : opening.origin.card.cornerRadius
        ZStack {
            // The glass answers touches of its own, which are the cards' here.
            Color.clear
                .frame(width: plate.width, height: plate.height)
                .crestGlass(
                    tint: folder.displayColor.color.opacity(CrestOpacity.statusSurface),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .position(x: plate.midX, y: plate.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            cards(items, in: layout, through: passage)
                // A card a finger moves out of the group is cut nowhere.
                .clipShape(
                    MobileOpenFolderWindow(
                        frame: plate.offsetBy(dx: -layout.panel.minX, dy: -layout.panel.minY)
                            .insetBy(dx: -flickReach, dy: -flickReach),
                        cornerRadius: cornerRadius)
                )
                .position(x: layout.panel.midX, y: layout.panel.midY)
            BrowserFolderGroup(folder: folder, depth: 0, context: context, headsOpenGroup: true)
                .frame(width: layout.heading.width, height: layout.heading.height)
                .position(x: layout.heading.midX, y: layout.heading.midY)
                .modifier(BrowserOpenGroupFade(progress: isShown ? 1 : 0, hidden: Self.headingHiddenAt, shown: 1))
        }
        .modifier(
            BrowserOpenGroupFade(progress: isShown ? 1 : 0, hidden: 0, shown: passage == nil ? 1 : Self.panelShownAt)
        )
        // A tab that comes or goes gives the panel another size.
        .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: items.map(\.id))
    }

    private func cards(
        _ items: [BrowserSidebarListItem], in layout: MobileOpenFolderLayout,
        through passage: MobileOpenFolderPassage?
    ) -> some View {
        ScrollView {
            MobileOpenFolderCards(
                items: items, folder: folder, context: context, layout: layout, passage: passage, isOpen: isShown,
                scrollOffset: opening.list.metrics.offset
            )
            .padding(MobileOpenFolderLayout.inset)
            // A tap between the cards only ends an edit of the name.
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: endEditing)
                    .accessibilityHidden(true)
            }
            .coordinateSpace(BrowserSidebarReorderSpace.scrollContent)
            .environment(\.browserSidebarScrollContentSpace, BrowserSidebarReorderSpace.scrollContent)
        }
        .environment(\.browserSidebarScrollRegionID, opening.list.scrollRegionID)
        .scrollBounceBehavior(.basedOnSize)
        // The cards fly in from outside the panel, and nothing scrolled out of
        // it may be lifted once they have.
        .scrollClipDisabled(!isSettled || !openFolder.isOpen || sidebarInteraction.isFlickingCard)
        .onScrollGeometryChange(for: MobileSidebarListState.Metrics.self) {
            MobileSidebarListState.Metrics($0)
        } action: { _, metrics in
            guard openFolder.isOpen else { return }
            _ = opening.list.measure(metrics, for: reorderState)
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
        } action: { frame in
            guard openFolder.isOpen else { return }
            opening.list.measure(regionFrame: frame, for: reorderState)
        }
        .frame(width: layout.panel.width, height: layout.panel.height)
        // The room between the cards is the panel's, not what lies under it.
        .contentShape(.rect)
    }

    /// The way between the panel and the group's card, or nil while the group
    /// fades in place. `room` is where the group stands in the window.
    private func passage(in room: CGRect) -> MobileOpenFolderPassage? {
        guard !reduceMotion, openFolder.returnsToCard else { return nil }
        return MobileOpenFolderPassage(
            card: opening.origin.place.frame, drawnAs: opening.origin.card, in: room,
            readsRightToLeft: layoutDirection == .rightToLeft)
    }

    // MARK: - Actions - Opening

    /// Sends the panel on its way once it has been drawn on the group's card,
    /// and gives it VoiceOver's focus as it comes to rest.
    private func leaveCard() {
        guard !hasLeftCard else { return }
        withAnimation(openFolder.motion, completionCriteria: .logicallyComplete) {
            hasLeftCard = true
        } completion: {
            guard openFolder.isOpen else { return }
            isSettled = true
            AccessibilityNotification.ScreenChanged().post()
        }
    }

    /// Puts away the keyboard the group's name holds, which keeps the name.
    private func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: - Actions - Dragging

    /// Closes the group once a carried tab rests outside its panel, as a
    /// folder does on a Home Screen. The drag goes on in the list below.
    private func watchDrag() {
        guard restObserver == nil else { return }
        restObserver = reorderState.addRestObserver { [openFolder, list = opening.list] pointer in
            if !list.regionFrame.contains(pointer) { openFolder.close() }
        }
    }

    private func stopWatching() {
        restObserver.map(reorderState.removeRestObserver)
        restObserver = nil
        reorderState.geometry.removeScrollRegion(for: opening.list.scrollRegionID)
    }
}

/// What shows of the cards of a tab group as its panel grows and shrinks: what
/// lies inside the panel as it is drawn then, which can be outside the place
/// the cards are laid out in.
private struct MobileOpenFolderWindow: Shape {
    // MARK: - Variables

    var frame: CGRect
    var cornerRadius: CGFloat

    var animatableData: AnimatablePair<CGRect.AnimatableData, CGFloat> {
        get { AnimatablePair(frame.animatableData, cornerRadius) }
        set {
            frame.animatableData = newValue.first
            cornerRadius = newValue.second
        }
    }

    // MARK: - Actions - Drawing

    func path(in rect: CGRect) -> Path {
        Path(
            roundedRect: frame.offsetBy(dx: rect.minX, dy: rect.minY), cornerRadius: max(cornerRadius, 0),
            style: .continuous)
    }
}
