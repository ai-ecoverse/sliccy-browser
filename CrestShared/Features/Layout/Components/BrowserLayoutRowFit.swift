import SwiftUI

/// Lays a row of pieces side by side where the core places them. The row
/// measures how narrow each piece may draw, how wide it stands while the row
/// has room and whether it grows, and the core answers where each stands:
/// what gives way where the row runs short, what folds into the row's More
/// menu, and how the rest share the room. A piece with nothing to show takes
/// no room, and a folded one sits past the row's end, where the row clips
/// it.
struct BrowserLayoutRowFit: Layout {
    // MARK: - Types

    /// The piece a subview draws, which the core places.
    struct PieceID: LayoutValueKey {
        static let defaultValue: UUID? = nil
    }

    /// The width down to which a subview shows its piece whole, before it
    /// shows a button for it; zero for one that narrows freely.
    struct WholeWidth: LayoutValueKey {
        static let defaultValue: CGFloat = 0
    }

    /// Marks the row's overflow button, which shows only once a piece folds.
    struct IsOverflow: LayoutValueKey {
        static let defaultValue = false
    }

    struct Cache {
        /// The narrowest each piece draws.
        var widths: [CGFloat] = []
        /// The width each piece takes while the row has room: its least
        /// width, or a compressible piece's full width.
        var full: [CGFloat] = []
        var grows: [Bool] = []
    }

    // MARK: - Static Variables

    /// How far past the row's end a folded piece sits, so the piece can tell
    /// it folded from where it is drawn.
    static let foldedOffset: CGFloat = 100_000

    /// Wider than any window: a piece this wide given all the room there is
    /// grows into the row's room, and a narrower one stops at its full size.
    private static let unbounded: CGFloat = 50_000

    // MARK: - Variables

    let row: LayoutRow
    let spacing: CGFloat
    /// Whether pieces fold; the editor keeps every piece in place to edit.
    let folds: Bool
    /// The pieces that never fold, as the core names them.
    let keptInView: [UUID]
    let core: CrestCore

    // MARK: - Initializers

    func makeCache(subviews: Subviews) -> Cache {
        var cache = Cache()
        for subview in subviews {
            let least = subview.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
            let most = subview.sizeThatFits(ProposedViewSize(width: .infinity, height: nil)).width
            let grows = most >= Self.unbounded
            cache.widths.append(least)
            cache.full.append(grows ? least : max(least, most))
            cache.grows.append(grows)
        }
        return cache
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = makeCache(subviews: subviews)
    }

    // MARK: - Actions - Layout

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let height =
            subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)).height }
            .max() ?? 0
        let pieces = subviews.indices.filter { subviews[$0][PieceID.self] != nil }
        let needed =
            pieces.reduce(0) { $0 + cache.full[$1] } + CGFloat(max(0, pieces.count - 1)) * spacing
        return CGSize(width: proposal.width ?? needed, height: proposal.height ?? height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let overflow = subviews.indices.first { subviews[$0][IsOverflow.self] }
        let measures = subviews.indices.compactMap { index in
            subviews[index][PieceID.self].map {
                LayoutMeasure(
                    componentID: $0, least: cache.widths[index], full: cache.full[index], grows: cache.grows[index],
                    whole: subviews[index][WholeWidth.self])
            }
        }
        let placement = try? core.query(
            PlaceRow(
                row: row, width: bounds.width, gap: spacing, folds: folds,
                moreWidth: overflow.map { cache.full[$0] } ?? 0, keptInView: keptInView, measures: measures,
                keepsInReach: false))
        let spots = Dictionary(
            (placement?.spots ?? []).map { ($0.componentID, $0) }, uniquingKeysWith: { first, _ in first })
        var fallback = bounds.minX
        for index in subviews.indices {
            if index == overflow {
                place(subviews[index], at: placement?.moreX, width: cache.full[index], in: bounds)
            } else if let id = subviews[index][PieceID.self], let spot = spots[id] {
                place(subviews[index], at: spot.isFolded ? nil : spot.x, width: spot.width, in: bounds)
            } else {
                // Without the core's answer, every piece stands at its full
                // width, one after another.
                place(subviews[index], at: fallback - bounds.minX, width: cache.full[index], in: bounds)
                fallback += cache.full[index] + spacing
            }
        }
    }

    /// Stands `subview` `width` wide `x` from the row's start, or past the
    /// row's end, where the row clips it, where it has no place.
    private func place(_ subview: LayoutSubview, at x: Double?, width: CGFloat, in bounds: CGRect) {
        guard let x else {
            subview.place(at: CGPoint(x: bounds.minX + Self.foldedOffset, y: bounds.minY), proposal: .zero)
            return
        }
        subview.place(
            at: CGPoint(x: bounds.minX + x, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: width, height: bounds.height))
    }
}
