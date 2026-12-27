import Foundation

extension LayoutItem {
    // MARK: - Actions - Reading

    /// Its pieces in the order they stand, none for one another device made
    /// that this version of Crest doesn't know.
    var pieces: [LayoutPiece] {
        switch self {
        case .layoutPiece(let piece): [piece]
        case .layoutRow(let row): row.items.flatMap(\.pieces)
        case .layoutKeptItem: []
        }
    }

    /// Whether it is a line of the address field alone.
    var isAddress: Bool {
        guard case .layoutPiece(let piece) = self else { return false }
        return piece.kind == .addressField
    }
}

extension LayoutPiece {
    /// The command a button of the layout runs, or nil for any other piece.
    var command: BrowserCommand? { actions?.cells.first?.command }

    /// The commands of its button, or of each button of a group.
    var buttonCommands: [BrowserCommand] { actions?.cells.compactMap(\.command) ?? [] }

    /// Whether it stands among the buttons of its row: one of them, or a group.
    var standsAsButton: Bool { command != nil || isGroup }
}
