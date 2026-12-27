import Foundation

/// How the layout editor reads the core's shares: the one two pieces' weights
/// make, the same split read from the other piece, and the one nearest where
/// the line between them is dragged.
extension LayoutShare {
    // MARK: - Variables

    /// The same split read from the second piece.
    var other: LayoutShare {
        Self.of(otherWeight, otherWeight: weight)
    }

    // MARK: - Actions - Reading

    /// The share whose weights are `weight` and `otherWeight`, or an even
    /// split where they make none of the core's.
    static func of(_ weight: Int, otherWeight: Int) -> LayoutShare {
        all.first { $0.weight == weight && $0.otherWeight == otherWeight } ?? .half
    }

    /// The share nearest to the first piece taking `fraction` of the room.
    static func nearest(_ fraction: Double) -> LayoutShare {
        all.min { abs($0.fraction - fraction) < abs($1.fraction - fraction) } ?? .half
    }
}
