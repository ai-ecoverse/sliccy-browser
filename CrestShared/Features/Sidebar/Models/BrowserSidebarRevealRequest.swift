import Foundation

/// A tab the window just opened or stepped to, which its list reveals once.
struct BrowserSidebarRevealRequest: Equatable {
    // MARK: - Types

    /// Where a row is: laid out at a frame in the same space as the list's
    /// viewport; not laid out yet, behind a row on the way to it that is,
    /// such as an open folder; or not laid out at all. A row not laid out
    /// carries how far down the list it falls, from 0 at the top to 1 at the
    /// foot, where the list goes so it lays the row out.
    enum Location {
        case placed(CGRect, viewport: CGRect)
        case leading(CGRect, viewport: CGRect, estimate: Double)
        case estimated(Double)
    }

    // MARK: - Static Variables

    /// How long a request waits for its list. One a list takes later, as when
    /// the person comes back to the Space, is stale and reveals nothing.
    private static let lifetime: Duration = .seconds(1)

    // MARK: - Variables

    let id = UUID()
    let tabID: UUID
    let spaceID: UUID
    /// A step follows the shown row only while it remains selected. A newly
    /// opened tab may be in the background.
    var followsSelection = false
    private let madeAt = ContinuousClock.now

    var isStale: Bool { ContinuousClock.now - madeAt > Self.lifetime }

    // MARK: - Actions - Revealing

    /// Where `space`'s list finds the tab's row now, read from the frames the
    /// list's rows registered for reordering in `scrollRegionID`; nil when
    /// the list has nothing to reveal. A pinned tab sits in the grid above
    /// the list, and a tab under a collapsed Saved section has no row. A tab
    /// inside a collapsed folder shows as the outermost collapsed folder,
    /// unless that folder keeps the tab's own row. While the row is not laid
    /// out, an open folder around it leads the list toward it, or else where
    /// the row falls among the rows the list draws.
    @MainActor func location(
        in space: SpaceModel, showsSavedTabs: Bool, reorder: BrowserSidebarReorderState, scrollRegionID: UUID
    ) -> Location? {
        guard spaceID == space.id, let tab = space.tabs.model(tabID), !tab.placement.isGrid,
            !tab.placement.isCollapsible || showsSavedTabs
        else { return nil }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        func frame(_ item: BrowserSidebarReorderItemID) -> CGRect? {
            reorder.geometry.frame(ofRow: item, in: assignment, scrollRegionID: scrollRegionID)
        }
        let enclosing = space.folderChain(from: tab.folderID)
        let collapsed = enclosing.lastIndex(where: \.isCollapsed)
        let rows = space.listedRows(showsSavedTabs: showsSavedTabs)
        guard let place = space.place(of: tab, in: rows) else { return nil }
        let estimate = (Double(place) + 0.5) / Double(rows.count)
        guard let viewport = reorder.geometry.scrollRegions[scrollRegionID] else { return .estimated(estimate) }
        if let row = frame(.tab(tabID)) ?? tab.splitGroupID.flatMap({ frame(.splitGroup($0)) }) {
            return .placed(row, viewport: viewport)
        }
        if let collapsed, let row = frame(.folder(enclosing[collapsed].id)) {
            return .placed(row, viewport: viewport)
        }
        let outside = enclosing[(collapsed.map { $0 + 1 } ?? 0)...]
        if let open = outside.lazy.compactMap({ frame(.folder($0.id)) }).first {
            return .leading(open, viewport: viewport, estimate: estimate)
        }
        return .estimated(estimate)
    }
}
