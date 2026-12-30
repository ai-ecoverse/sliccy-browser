import SwiftUI

/// What the sidebar draws where the window has a layout of its own: the parts
/// of its side, and what the system's column holds beside it. Without one, the
/// sidebar draws itself as Crest first had it.
struct MobileSideArrangement {
    // MARK: - Types

    /// A line that pages with the Space. The one with the open tabs keeps its
    /// view, and so the place of its list, from one layout to the next, whose
    /// pieces are others.
    struct BodyLine: Identifiable {
        let id: UUID?
        let line: BrowserLayoutLine
        let holdsOpenTabs: Bool

        init(_ line: BrowserLayoutLine) {
            self.line = line
            holdsOpenTabs = line.places.contains { $0.item.pieces.contains { $0.kind == .openTabs } }
            id = holdsOpenTabs ? nil : line.id
        }
    }

    // MARK: - Variables

    /// The parts of the side the sidebar draws, all of them empty where the
    /// layout has no such side.
    let parts: LayoutEdgeParts
    /// Whether the side draws as a rail of icons.
    let isRail: Bool
    /// The columns the side stands on.
    let grid: LayoutGrid
    /// The room the window's own buttons take at the start of its first line.
    let headInset: CGFloat
    /// The room they take over its first line, where they don't fit beside it.
    let topInset: CGFloat
    /// What the system's column holds, or nil for a window with none.
    let column: TouchColumnPlacement?
    /// The buttons visionOS's toolbar holds after the column's.
    let ornamentKeeps: [BrowserCommand]
    /// Whether the address field goes out of sight with the sidebar.
    let sidebarHoldsAddress: Bool
    /// What the pieces act on.
    let pieces: MobileLayoutPieceContext
    /// The lines over the pages of the Spaces.
    let headLines: [BrowserLayoutLine]
    /// The lines that page with the Space.
    let bodyLines: [BodyLine]

    /// How much farther in than the rest its first line starts.
    var firstLineInset: CGFloat { max(0, headInset - MobileLayoutSideLines.inset) }

    /// Whether one of its lines is the address field, whose place the
    /// Library's search takes while it is open.
    var holdsAddress: Bool { parts.head.contains { $0.isAddress } }

    /// Whether the open tabs stand down this side, rather than across a bar.
    var holdsOpenTabs: Bool { bodyLines.contains(where: \.holdsOpenTabs) }

    // MARK: - Initializers

    @MainActor init(_ placement: TouchWindowPlacement, pieces: MobileLayoutPieceContext) {
        let side = placement.sidebar
        parts = side?.parts ?? LayoutEdgeParts(leading: [], head: [], body: [], foot: [], trailing: [])
        isRail = side?.isRail == true
        headInset = CGFloat(side?.headInset ?? 0)
        topInset = CGFloat(side?.topInset ?? 0)
        column = placement.column
        ornamentKeeps = placement.ornamentKeeps
        sidebarHoldsAddress = placement.sidebarHoldsAddress
        self.pieces = pieces
        let (parts, isRail) = (parts, isRail)
        let grid = side?.grid ?? LayoutGrid(count: 1, column: 0, gap: 0)
        self.grid = grid
        func lines(of items: [LayoutItem]) -> [BrowserLayoutLine] {
            BrowserLayoutLine.lines(of: items, columns: grid.count, inRail: isRail, core: pieces.browser.core)
        }
        headLines = lines(of: parts.head)
        bodyLines = lines(of: parts.body).map(BodyLine.init)
    }
}

extension EnvironmentValues {
    /// How the sidebar stands in a window with a layout of its own, or nil
    /// for the sidebar as Crest first had it.
    @Entry var mobileSideArrangement: MobileSideArrangement?
}
