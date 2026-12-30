/// A piece of the bar where the editor shows it, which a finger can touch.
struct MobileBarSpot: Hashable {
    // MARK: - Types

    enum Place {
        /// In the row or at an end of the address.
        case bar
        /// In the closed iPhone Duo's column.
        case column
        /// Among the pieces the bar leaves out.
        case tray
    }

    // MARK: - Variables

    let place: Place
    let piece: BarPiece

    // MARK: - Initializers

    init(_ place: Place, _ piece: BarPiece) {
        self.place = place
        self.piece = piece
    }

    /// Where a screen that shows `fitted` has `piece`.
    init(of piece: BarPiece, in fitted: BarFitted) {
        let place: Place =
            fitted.column.contains(piece) ? .column : fitted.unplaced.contains(piece) ? .tray : .bar
        self.init(place, piece)
    }
}
