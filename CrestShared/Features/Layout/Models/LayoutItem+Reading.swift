import Foundation

extension LayoutItem {
    // MARK: - Actions - Reading

    /// The piece it is, when it is one.
    var piece: LayoutPiece? {
        guard case .layoutPiece(let piece) = self else { return nil }
        return piece
    }

    /// The row it is, when it is one.
    var row: LayoutRow? {
        guard case .layoutRow(let row) = self else { return nil }
        return row
    }
}
