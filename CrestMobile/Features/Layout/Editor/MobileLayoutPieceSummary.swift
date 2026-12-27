import Foundation

/// What the editor of a wide window calls a piece, and says of it. Words for
/// a finger come from the core's pieces for touch; one the Mac alone offers
/// goes by its command or its kind.
struct MobileLayoutPieceSummary {
    // MARK: - Variables

    let title: LocalizedStringResource
    let symbol: String
    let about: LocalizedStringResource?

    // MARK: - Initializers

    init(_ piece: LayoutPiece) {
        let button = piece.actions?.cells.first
        if piece.isGroup {
            title = piece.title
            symbol = piece.kind.symbol
            about = piece.summary
        } else if let offered = TouchLayoutPiece.offered(as: piece) {
            title = offered.title
            symbol = offered.symbol
            about = offered.about
        } else if let command = button?.command {
            title = command.shortTitle ?? command.title
            symbol = command.symbol
            about = command.summary
        } else {
            title = button?.unknownTitle ?? piece.kind.title
            symbol = button == nil ? piece.kind.symbol : LayoutActionCell.unknownSymbol
            about = nil
        }
    }
}

extension TouchLayoutPiece {
    // MARK: - Actions - Naming

    /// The one a piece of a layout was offered as, or nil for one no touch
    /// device offers. The Spaces go by one name in either of their kinds.
    static func offered(as piece: LayoutPiece) -> TouchLayoutPiece? {
        if piece.kind == .spaceSelector { return .spaces }
        return all.first { $0.kind == piece.kind && $0.command == piece.actions?.cells.first?.command }
    }

    // MARK: - Actions - Making

    /// A new piece like this one, with no size yet, so wherever it lands it
    /// starts at that place's own. The button it runs goes by an identity of
    /// its own, as a layout holds each only once.
    func made(id: UUID) -> LayoutPiece {
        LayoutPiece(
            id: id, kind: kind, units: 0, grows: false, breadth: 0, weight: 1, holds: nil, lead: 0, startsLine: false,
            hidesTitle: false, keepsRoom: false, limitsPins: false, iconSize: nil,
            actions: command.map {
                LayoutActions(
                    split: .columns, cells: [LayoutActionCell(id: UUID(), command: $0, hides: false)], stays: false)
            }, isSized: false)
    }

    /// The edit that adds one, identified `id`, wherever the core first finds
    /// it room.
    func added(id: UUID) -> LayoutEdit {
        command.map { .addLayoutAction(AddLayoutAction(command: $0, id: id)) }
            ?? .addLayoutPiece(AddLayoutPiece(kind: kind, id: id))
    }
}
