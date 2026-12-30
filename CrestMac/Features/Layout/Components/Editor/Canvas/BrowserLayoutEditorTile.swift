import SwiftUI

/// One thing the layout editor's canvas draws and moves by itself: a piece on
/// its plate, or a button of a group over the group's. A button keeps its tile
/// as it joins a group, moves within it and comes out of it, so it glides from
/// where it stood.
struct BrowserLayoutEditorTile {
    // MARK: - Types

    /// What a tile is found by. A group and its buttons go by names of their
    /// own, as a group keeps the identity of the button it was made on.
    enum ID: Hashable {
        /// A piece other than a button, or a group.
        case piece(UUID)
        /// A button, on its own or in a group.
        case button(UUID)
    }

    // MARK: - Variables

    let id: ID
    /// What the tile draws: a piece, or a group's button as a piece of its
    /// own.
    let piece: LayoutPiece
    let frame: CGRect
    /// The piece the tile is, or the group it is a button of.
    let placement: BrowserLayoutEditorFrames.Placement

    /// Whether the tile is a button of a group.
    var isMember: Bool { piece.id != placement.piece.id }

    /// Whether the tile is a group whose buttons stand over it on tiles of
    /// their own.
    var holdsButtons: Bool { piece.isGroup && !piece.buttons.isEmpty }

    // MARK: - Actions - Making

    /// The tiles of the piece at `placement`: a group's plate, then each of
    /// `buttons` over it, where the group draws them; any other piece alone.
    static func tiles(
        of placement: BrowserLayoutEditorFrames.Placement, buttons: [(button: LayoutPiece, frame: CGRect)]
    ) -> [Self] {
        [Self(id: placement.piece.tileID, piece: placement.piece, frame: placement.frame, placement: placement)]
            + buttons.map { Self(id: $0.button.tileID, piece: $0.button, frame: $0.frame, placement: placement) }
    }

    // MARK: - Actions - Measuring

    /// How far `point` stands from the tile, nothing over it.
    func distance(to point: CGPoint) -> CGFloat {
        hypot(
            max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
    }
}

extension LayoutPiece {
    /// The tile the layout editor's canvas draws the piece on.
    var tileID: BrowserLayoutEditorTile.ID {
        guard !isGroup, let button = actions?.cells.first else { return .piece(id) }
        return .button(button.id)
    }

    /// The tiles the canvas draws the piece on: its own, and each of its
    /// buttons' where it is a group.
    var tileIDs: [BrowserLayoutEditorTile.ID] {
        [tileID] + (isGroup ? buttons.map(\.tileID) : [])
    }
}
