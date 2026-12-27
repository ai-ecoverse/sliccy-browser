import SwiftUI

/// Where the list puts a row it brings into view.
struct MobileSidebarRowPlacement: Sendable {
    // MARK: - Types

    typealias Distance = @Sendable (_ row: CGRect, _ height: CGFloat, _ underlap: CGFloat) -> CGFloat

    // MARK: - Static Variables

    /// The middle of the list, or wherever the row is while any of it shows.
    static let middleUnlessSeen = Self(precedence: 0) { row, height, underlap in
        row.maxY > 0 && row.minY < height + underlap ? 0 : middleDistance(to: row, in: height)
    }
    /// No further than it takes to show the whole row.
    static let nearest = Self(precedence: 1) { row, height, _ in
        nearestDistance(to: row, in: height, above: 0, below: 0)
    }
    /// As `nearest`, with room around the row for the rows beside it, as a
    /// tab that opens gets on the Mac.
    static let nearestWithRoom = Self(precedence: 2) { row, height, _ in
        nearestDistance(to: row, in: height, above: CrestSpacing.small, below: CrestLayout.minimumHitTarget)
    }
    static let middle = Self(precedence: 3) { row, height, _ in
        middleDistance(to: row, in: height)
    }

    /// How far a row may lie past an edge and still count as whole in view.
    private static let tolerance: CGFloat = 0.5

    // MARK: - Variables

    /// Which of two placements asked for the same row counts.
    private let precedence: Int
    /// How far the list scrolls to put a row there, in a list so high whose
    /// rows still show for `underlap` below it. A row lies where the list's
    /// own coordinates put it now.
    let distance: Distance

    // MARK: - Initializers

    private init(precedence: Int, distance: @escaping Distance) {
        self.precedence = precedence
        self.distance = distance
    }

    // MARK: - Actions - Comparing

    func takesPrecedence(over other: Self) -> Bool {
        precedence > other.precedence
    }

    // MARK: - Actions - Measuring

    private static func middleDistance(to row: CGRect, in height: CGFloat) -> CGFloat {
        row.midY - height / 2
    }

    private static func nearestDistance(
        to row: CGRect, in height: CGFloat, above: CGFloat, below: CGFloat
    ) -> CGFloat {
        guard row.minY < -tolerance || row.maxY > height + tolerance else { return 0 }
        let distanceToTop = row.minY - above
        let distanceToFoot = row.maxY + below - height
        // Never so far down that the row's top goes out of view instead.
        return distanceToFoot > 0 ? min(distanceToFoot, distanceToTop) : min(0, distanceToTop)
    }
}
