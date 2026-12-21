import CoreGraphics
import Foundation

/// A temporary layout for one lift. The session remains unchanged until drop.
/// Removing the source interval and inserting one destination interval moves
/// every following section, including headers and nested folder boundaries.
/// Each moves only what shares its column: the source's column closes where
/// the lift left it, and the gap opens in the column of the Space it is
/// aimed at, which may be another Space's laid out beside it.
struct BrowserSidebarReorderLayout: Equatable {
    struct Gap: Equatable {
        enum Anchor: Equatable {
            case before(BrowserSidebarReorderItemID)
            case after(BrowserSidebarReorderItemID)
            case emptySection(BrowserSidebarReorderSection, BrowserSpaceRuntimeAssignment)
        }

        let section: BrowserSidebarReorderSection
        let anchor: Anchor
        /// Position in the resting layout, before removing the source.
        let frame: CGRect
        let containingFolders: Set<UUID>
    }

    var sourceID: BrowserSidebarReorderItemID?
    var sourceFrame: CGRect = .zero
    var hiddenIDs: Set<BrowserSidebarReorderItemID> = []
    var gap: Gap?
    var sourceIsGrid = false
    /// The pinned grids the lift resizes, each moving what lies below it in
    /// its column: the source's, which a lifted pin leaves, and the one a pin
    /// is aimed into.
    var grids: [Grid] = []
    var removedFrames: [CGRect] = []
    var batchHeight: CGFloat?

    var gapHeight: CGFloat { batchHeight ?? (sourceIsGrid ? CrestLayout.sidebarRowHeight : height) }

    var isActive: Bool { sourceID != nil }
    var height: CGFloat { sourceFrame.height }

    var gapFrame: CGRect? {
        gap.map {
            CGRect(
                x: $0.frame.minX, y: resting($0.frame.minY, inColumnOf: $0.frame), width: $0.frame.width,
                height: gapHeight)
        }
    }

    func topSpace(for id: BrowserSidebarReorderItemID) -> CGFloat {
        gap?.anchor == .before(id) ? gapHeight : 0
    }

    func bottomSpace(for id: BrowserSidebarReorderItemID) -> CGFloat {
        gap?.anchor == .after(id) ? gapHeight : 0
    }

    func frame(for row: BrowserSidebarReorderRow) -> CGRect? {
        guard isActive, !row.usesGridOrdering else { return row.frame }
        guard !hiddenIDs.contains(row.id) else { return nil }
        let containsGap = row.id.folderID.map { gap?.containingFolders.contains($0) == true } ?? false
        return project(row.frame, containsGap: containsGap)
    }

    func frame(for zone: BrowserSidebarReorderZone) -> CGRect? {
        guard isActive else { return zone.frame }
        return zone.target.frame(zone.frame, in: self)
    }

    /// `frame` as the lift moves what shares its column: the source removed
    /// and the gap opened, with the gap inside it when it `containsGap`.
    func projected(_ frame: CGRect, containsGap: Bool) -> CGRect {
        project(frame, containsGap: containsGap)
    }

    /// Whether the run `section`, measured at `frame`, holds the open gap:
    /// the gap is in it, in a folder inside it, or opens within its frame.
    func holdsGap(_ section: BrowserSidebarReorderSection, at frame: CGRect) -> Bool {
        section == gap?.section
            || section.parentFolderID.map { gap?.containingFolders.contains($0) == true } == true
            || (gap.map { frame.minY < $0.frame.minY && frame.maxY >= $0.frame.minY } ?? false)
    }

    private static func sharesColumn(_ frame: CGRect, with other: CGRect) -> Bool {
        frame.maxX > other.minX && frame.minX < other.maxX
    }

    /// Where `y`, in the column of `frame`, rests once the source leaves its
    /// column and each grid in that column takes its new height.
    private func resting(_ y: CGFloat, inColumnOf frame: CGRect) -> CGFloat {
        var result = y
        if Self.sharesColumn(frame, with: sourceFrame) {
            let intervals = removedFrames.isEmpty ? (sourceIsGrid ? [] : [sourceFrame]) : removedFrames
            result -= intervals.reduce(CGFloat.zero) { $0 + min($1.height, max(0, y - $1.minY)) }
        }
        for grid in grids where Self.sharesColumn(frame, with: grid.frame) && y >= grid.frame.maxY - 0.5 {
            result += grid.heightDelta
        }
        return result
    }

    private func project(_ frame: CGRect, containsGap: Bool) -> CGRect {
        let top = resting(frame.minY, inColumnOf: frame)
        var result = CGRect(
            x: frame.minX, y: top, width: frame.width,
            height: max(0, resting(frame.maxY, inColumnOf: frame) - top))
        guard let gap, let gapFrame, Self.sharesColumn(frame, with: gap.frame) else { return result }
        if containsGap {
            result.size.height += gapHeight
        } else if result.minY >= gapFrame.minY - 0.5 {
            result.origin.y += gapHeight
        }
        return result
    }
}

extension BrowserSidebarReorderLayout {
    /// A pinned grid at `frame` whose lift changes its height by `heightDelta`.
    struct Grid: Equatable {
        let frame: CGRect
        let heightDelta: CGFloat
    }
}
