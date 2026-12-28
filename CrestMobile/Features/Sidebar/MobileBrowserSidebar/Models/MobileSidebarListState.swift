import SwiftUI

/// One Space's tab list as it stands: what it lists, where it lies in the
/// window, how far it has scrolled and where its rows are.
///
/// Much of it changes on every scroll frame, so it is kept by reference and
/// nothing observes it: a scroll never rebuilds the list. Rows are given in
/// the list's own coordinates, from the top of what shows of it.
@MainActor
final class MobileSidebarListState {
    // MARK: - Types

    /// What the list and its window show, as far as following the shown tab
    /// needs it.
    struct Scene: Equatable {
        /// Whether the person sees this list, or would with its Space shown.
        let listIsOnScreen: Bool
        /// Whether the person sees this list now.
        let isShown: Bool
        /// The tab the window shows in the Space.
        let shownTabID: UUID?
        /// Whether that tab has a row in the list; see `hasRow(_:)`.
        let shownTabHasRow: Bool
        let showsSavedTabs: Bool
        /// How the open tabs show.
        let openTabsLook: OpenTabsLook
        /// Whether a fold has them show as the cards of a half.
        let isHalfFolded: Bool
        /// The half of a partly folded window the list stands on, or nil.
        let cardsHalf: MobileCardsHalf?
        /// Whether the person is working in the list, which must not move
        /// under them meanwhile.
        let isWorkedIn: Bool
        let revealRequest: BrowserSidebarRevealRequest?
        /// What the selection wears on a row.
        let accent: Color
        let reducesMotion: Bool

        /// Whether the open tabs stand in one line of cards.
        var showsDeck: Bool { openTabsLook.movesSideways }
        /// Whether the open tabs stand as cards rather than rows.
        var showsCards: Bool { openTabsLook.showsPictures }

        /// Whether every open tab has another place here than in `other`: in
        /// another look, or on another half of a folded window.
        func rearranges(_ other: Scene) -> Bool {
            openTabsLook != other.openTabsLook || isHalfFolded != other.isHalfFolded || cardsHalf != other.cardsHalf
        }
    }

    /// What the scroll view tells of itself.
    struct Metrics: Equatable {
        // MARK: - Variables

        /// Where the part of the content that shows starts, under what stands
        /// over the list.
        var visibleOrigin = CGPoint.zero
        var offset: CGFloat = 0
        var contentHeight: CGFloat = 0
        /// The height of what shows, which leaves out the insets.
        var viewportHeight: CGFloat = 0
        /// How far below that rows still show, beneath the controls at the
        /// sidebar's foot.
        var underlap: CGFloat = 0

        /// The furthest the list scrolls.
        var maximumOffset: CGFloat { max(0, contentHeight - viewportHeight) }

        // MARK: - Initializers

        init() {}

        init(_ geometry: ScrollGeometry) {
            offset = geometry.contentOffset.y + geometry.contentInsets.top
            visibleOrigin = CGPoint(x: geometry.visibleRect.minX, y: offset)
            contentHeight = geometry.contentSize.height
            viewportHeight = geometry.containerSize.height
            underlap = geometry.contentInsets.bottom
        }
    }

    /// Where a row that is not laid out lies in the list's content: where it
    /// last lay, or where the order of the rows puts it.
    private struct AwayRow {
        let frame: CGRect
        /// The content's height at the time. A list of another height may have
        /// moved the row.
        let contentHeight: CGFloat
    }

    // MARK: - Variables

    let scrollRegionID: UUID
    private(set) var space: SpaceModel?
    private(set) var interaction: BrowserSidebarInteractionState?
    private(set) var capabilities = BrowserInteractionCapabilities()
    var scene: Scene?
    /// The list's frame in the window.
    private(set) var regionFrame = CGRect.zero
    private(set) var metrics = Metrics()
    /// Whether the list is scrolling, by touch or by itself.
    var isScrolling = false
    /// Whether the content has kept its height since the follower last looked,
    /// and what it was then. Rows that open, close or are added change it over
    /// several frames.
    private(set) var isStill = true
    /// Whether the list itself has kept its size since then, which a fold that
    /// comes or goes changes over several frames.
    private(set) var keepsSize = true
    private var lookedContentHeight: CGFloat?
    private var lookedSize = CGSize.zero
    private var lastContentOrigin: CGPoint?
    private var awayRows: [UUID: AwayRow] = [:]

    var size: CGSize { regionFrame.size }
    var isMeasured: Bool { !regionFrame.isEmpty && metrics.viewportHeight > 0 && metrics.contentHeight > 0 }
    private var reorderState: BrowserSidebarReorderState? { interaction?.sidebarReorderState }
    var hasLiftInFlight: Bool { reorderState?.hasLiftInFlight == true }
    /// Whether a page that zooms out of the list's rows, and back into them,
    /// lies over the list.
    var liesUnderPage: Bool { capabilities.usesNativeNavigationTransition && scene?.listIsOnScreen != true }

    // MARK: - Initializers

    init(scrollRegionID: UUID) {
        self.scrollRegionID = scrollRegionID
    }

    // MARK: - Actions - Listing

    /// Lists `space` in the window whose sidebar `interaction` is.
    func list(
        _ space: SpaceModel, in interaction: BrowserSidebarInteractionState,
        capabilities: BrowserInteractionCapabilities
    ) {
        self.space = space
        self.interaction = interaction
        self.capabilities = capabilities
        awayRows = [:]
        lookedContentHeight = nil
        // A list that comes back at the frame it had is not measured again.
        if !regionFrame.isEmpty { measure(regionFrame: regionFrame, for: interaction.sidebarReorderState) }
    }

    // MARK: - Actions - Measuring

    /// Takes what the scroll view tells of itself, and returns how far its
    /// visible origin moved.
    func measure(_ metrics: Metrics, for reorderState: BrowserSidebarReorderState) -> CGSize {
        let previous = self.metrics.visibleOrigin
        if self.metrics.contentHeight != metrics.contentHeight { isStill = false }
        self.metrics = metrics
        publish(to: reorderState)
        return CGSize(width: metrics.visibleOrigin.x - previous.x, height: metrics.visibleOrigin.y - previous.y)
    }

    /// Notes that the follower looks at the list now.
    func noteLook() {
        isStill = lookedContentHeight.map { $0 == metrics.contentHeight } ?? true
        lookedContentHeight = metrics.contentHeight
        keepsSize = lookedSize == size
        lookedSize = size
    }

    /// Takes the list's frame in the window.
    func measure(regionFrame frame: CGRect, for reorderState: BrowserSidebarReorderState) {
        regionFrame = frame
        reorderState.geometry.register(scrollRegionFrame: frame, for: scrollRegionID)
        publish(to: reorderState)
    }

    /// Forwards live scroll-origin changes and lift-time scroll movement to
    /// the reorder state so frozen-origin hit testing stays aligned while
    /// scrolling during a lift.
    private func publish(to reorderState: BrowserSidebarReorderState) {
        guard !regionFrame.isEmpty else { return }
        let origin = CGPoint(
            x: regionFrame.minX - metrics.visibleOrigin.x, y: regionFrame.minY - metrics.visibleOrigin.y)
        reorderState.geometry.register(scrollContentOrigin: origin, for: scrollRegionID)
        if let previous = lastContentOrigin, reorderState.isDragging {
            let visualOffset = origin.y - previous.y
            if visualOffset != 0 {
                reorderState.geometry.scrollableContentDidMove(
                    in: scrollRegionID, by: CGSize(width: 0, height: visualOffset))
            }
        }
        lastContentOrigin = origin
    }

    // MARK: - Actions - Finding Rows

    /// Whether the list has a row or a card of its own for `tab`. A pinned tab
    /// and a Start Page have none.
    static func hasRow(_ tab: TabStateModel) -> Bool {
        !tab.isStartPage && !tab.placement.isGrid
    }

    /// Whether the row of `tab` is closed away in the saved section.
    func isClosedAway(_ tab: TabStateModel) -> Bool {
        tab.placement.isCollapsible && scene?.showsSavedTabs != true
    }

    /// Whether the list draws `tab` in a card: its own, its split's or its
    /// group's.
    func showsAsCard(_ tab: TabStateModel) -> Bool {
        scene?.showsCards == true && tab.placement == .current
    }

    /// Whether the person carries `tab`, alone or with its split.
    func isLifted(_ tab: TabStateModel) -> Bool {
        guard let reorderState else { return false }
        return reorderState.isLifted(.tab(tab.id))
            || tab.splitGroupID.map { reorderState.isLifted(.splitGroup($0)) } == true
    }

    /// Where the row of `tab` lies now, or nil while none is laid out. A tab
    /// inside a split has a row of its own there; the split's stands for it
    /// only while that is missing. A tab in a group's card lies where that
    /// does. A few lookups, cheap enough for every scroll frame.
    func row(of tab: TabStateModel) -> CGRect? {
        if standsInDeck(tab) { return deck }
        return frame(of: .tab(tab.id)) ?? tab.splitGroupID.flatMap { frame(of: .splitGroup($0)) }
            ?? groupCard(around: tab)
    }

    /// Whether the card of `tab` stands in the one line of cards, which brings it
    /// to the middle itself. The list only brings the line into view.
    private func standsInDeck(_ tab: TabStateModel) -> Bool {
        scene?.showsDeck == true && tab.placement == .current
    }

    /// Where the one line of cards lies, or nil until it is laid out.
    private var deck: CGRect? {
        guard let space, let reorderState else { return nil }
        return reorderState.geometry.deckFrames[BrowserSpaceRuntimeAssignment(space: space)]?
            .offsetBy(dx: 0, dy: -metrics.offset)
    }

    /// Where the card of the group around `tab` lies, or nil where the tab
    /// stands in no such card or it is not laid out.
    private func groupCard(around tab: TabStateModel) -> CGRect? {
        guard showsAsCard(tab), tab.folderID != nil else { return nil }
        return space?.folderChain(from: tab.folderID).last.flatMap { frame(of: .folder($0.id)) }
    }

    /// Whether `tab`, whose own row is `width` wide, shares one row with the
    /// rest of its split: a part never takes more than half of it.
    func sharesOneRow(_ tab: TabStateModel, width: CGFloat) -> Bool {
        guard let split = tab.splitGroupID.flatMap({ frame(of: .splitGroup($0)) }) else { return false }
        return width * 2 <= split.width
    }

    /// All that has to be in view of the row of `tab` at `row`: the ring around
    /// a card lies outside its frame.
    func reach(of tab: TabStateModel, at row: CGRect) -> CGRect {
        showsAsCard(tab) ? row.insetBy(dx: 0, dy: -(BrowserTabCard.ringWidth + CrestSpacing.extraSmall)) : row
    }

    /// Notes where the row of `tab` lies, for once it is no longer laid out.
    func remember(_ row: CGRect, of tab: TabStateModel) {
        awayRows[tab.id] = AwayRow(
            frame: row.offsetBy(dx: 0, dy: metrics.offset), contentHeight: metrics.contentHeight)
    }

    /// About where the row of `tab` lies while none is laid out, or nil when
    /// the list draws none or nothing tells yet. Where it last lay counts for
    /// as long as the content keeps its height, or until the list was there and
    /// had no such row. After that the rows are walked in order, once for each
    /// height the content comes to rest at, and never while the list scrolls.
    func awayRow(of tab: TabStateModel) -> CGRect? {
        guard !standsInDeck(tab) else { return nil }
        let mayWalkRows = isStill && !isScrolling
        if let away = awayRows[tab.id], !mayWalkRows || away.contentHeight == metrics.contentHeight {
            return away.frame.offsetBy(dx: 0, dy: -metrics.offset)
        }
        guard mayWalkRows, let row = estimatedRow(of: tab) else { return nil }
        remember(row, of: tab)
        return row
    }

    /// Forgets where the row of `tab` lay, as it is not there.
    func forgetPlace(of tab: TabStateModel) {
        awayRows[tab.id] = nil
    }

    /// Where the order of the rows puts the row of `tab`: as many rows of the
    /// usual height from the nearest row that is laid out as lie between them,
    /// or from the top of the list where none is. The nearer the list comes,
    /// the less rows of other heights count.
    private func estimatedRow(of tab: TabStateModel) -> CGRect? {
        guard let space, let scene, isMeasured else { return nil }
        let rows = space.listedRows(showsSavedTabs: scene.showsSavedTabs, showsCards: scene.showsCards)
        guard let place = space.place(of: tab, in: rows) else { return nil }
        // A closed folder around the tab, or a group's card, stands for it.
        if let row = frame(of: rows, at: place) { return row }
        let rowHeight = metrics.contentHeight / CGFloat(rows.count)
        var middle = rowHeight * (CGFloat(place) + 0.5) - metrics.offset
        for steps in 1..<rows.count {
            let distance = rowHeight * (CGFloat(steps) - 0.5)
            if let above = frame(of: rows, at: place - steps) {
                middle = above.maxY + distance
                break
            }
            if let below = frame(of: rows, at: place + steps) {
                middle = below.minY - distance
                break
            }
        }
        let height = CrestLayout.minimumHitTarget
        return CGRect(x: 0, y: middle - height / 2, width: size.width, height: height)
    }

    /// Where the row at `place` among `rows` lies, or nil where there is none
    /// or none is laid out. An open folder's frame holds the rows inside it
    /// too, and tells nothing of its own, unless it is a card.
    private func frame(of rows: [SidebarRow], at place: Int) -> CGRect? {
        guard rows.indices.contains(place) else { return nil }
        let row = rows[place]
        guard !row.kind.opensList || isOneRow(row.id) else { return nil }
        return frame(of: BrowserSidebarReorderItemID(row))
    }

    /// Whether the folder `folderID` takes one row of its list, closed or as a
    /// card.
    private func isOneRow(_ folderID: UUID) -> Bool {
        guard let folder = space?.folders.model(folderID) else { return false }
        return folder.isCollapsed || (scene?.showsCards == true && folder.location == .current)
    }

    private func frame(of item: BrowserSidebarReorderItemID) -> CGRect? {
        guard let space, let reorderState, !regionFrame.isEmpty else { return nil }
        return reorderState.geometry.frame(
            ofRow: item, in: BrowserSpaceRuntimeAssignment(space: space), scrollRegionID: scrollRegionID
        ).map(local)
    }

    private func local(_ frame: CGRect) -> CGRect {
        frame.offsetBy(dx: -regionFrame.minX, dy: -regionFrame.minY)
    }
}
