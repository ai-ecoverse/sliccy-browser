import SwiftUI

/// What a piece is to the person who places it: a kind of piece, which for
/// one of actions is a group of buttons, or for a button the command it runs,
/// which says what the button is called, draws and does. A button whose
/// command a later Crest added goes by what the core calls one.
struct BrowserLayoutPart: Hashable {
    // MARK: - Variables

    let kind: LayoutPieceKind
    /// The command a button runs, or nil for any other piece.
    let command: BrowserCommand?
    /// The button whose command a later Crest added, or nil for any other
    /// part.
    private var unknown: UUID?

    var title: LocalizedStringResource {
        guard let command else {
            return unknown.map { LayoutActionCell(id: $0, command: nil, hides: false).unknownTitle } ?? kind.title
        }
        return command.shortTitle ?? command.title
    }

    var symbol: String { command?.symbol ?? (unknown == nil ? kind.symbol : LayoutActionCell.unknownSymbol) }

    /// Whether a layout holds the part no more than once. It may hold many
    /// groups, and many buttons it can't name.
    var standsOnce: Bool {
        !kind.allowsMany && (command != nil || kind != .actions)
    }

    // MARK: - Initializers

    init(_ kind: LayoutPieceKind) {
        self.kind = kind
        command = nil
    }

    init(_ command: BrowserCommand) {
        kind = .actions
        self.command = command
    }

    init(_ button: LayoutActionCell) {
        kind = .actions
        command = button.command
        unknown = button.command == nil ? button.id : nil
    }

    // MARK: - Actions - Making

    /// A new piece of this part with no size yet, a size no place allows, so
    /// wherever it lands it starts at that place's standard size. A button
    /// that `hides` leaves its row while it can't run. One of actions that
    /// names none is an empty group.
    func unsized(id: UUID, cellID: UUID = UUID(), hides: Bool = false) -> LayoutPiece {
        LayoutPiece(
            id: id, kind: kind, units: 0, grows: false, breadth: 0, weight: 1, holds: nil, lead: 0, startsLine: false,
            hidesTitle: false, keepsRoom: false, limitsPins: false, iconSize: nil,
            actions: actions(cellID: cellID, hides: hides), isSized: false)
    }

    /// What a new piece of this part runs: its one button, or nothing yet in a
    /// group, which stays one; nil for a piece of any other kind.
    private func actions(cellID: UUID, hides: Bool) -> LayoutActions? {
        guard kind == .actions else { return nil }
        guard command != nil || unknown != nil else { return LayoutActions(split: .columns, cells: [], stays: true) }
        let button = LayoutActionCell(id: cellID, command: command, hides: hides)
        return LayoutActions(split: .columns, cells: [button], stays: false)
    }
}

extension LayoutPiece {
    /// A button that leaves its row while its command can't run, standing on
    /// its own or held in an address field.
    struct HidingButton: Equatable {
        let id: UUID
        let command: BrowserCommand
    }

    /// What the piece is to the person who placed it, a group by its first
    /// button, or as a group while it holds none.
    var part: BrowserLayoutPart {
        actions?.cells.first.map { BrowserLayoutPart($0) } ?? BrowserLayoutPart(kind)
    }

    /// What the piece is called: a group, by each of its buttons in turn, or
    /// as a group while it holds none.
    var title: LocalizedStringResource {
        guard isGroup, !buttons.isEmpty else { return part.title }
        let names = buttons.map { String(localized: $0.part.title) }
        // The names are localized already, so the list of them has no words
        // of its own to look up.
        return LocalizedStringResource(stringLiteral: names.formatted(.list(type: .and)))
    }

    /// What the piece does, in a sentence, a group's buttons together. A
    /// button says what its command does, and nothing where the command has
    /// no more to say than its name.
    var summary: LocalizedStringResource? {
        guard let actions, !isGroup else { return kind.summary }
        return actions.cells.first?.command?.summary
    }

    /// Whether the piece is a group of buttons sharing its room, rather than a
    /// plain button: more than one, or placed as a group, whatever it holds.
    var isGroup: Bool { actions.map { $0.stays || $0.cells.count > 1 } ?? false }

    /// The buttons the piece is, each as a piece of its own by the identity a
    /// window finds it by: a plain button's own, and in a group each cell's.
    /// None for any other piece.
    var buttons: [LayoutPiece] {
        guard let actions else { return [] }
        guard isGroup else { return [self] }
        return actions.cells.map { BrowserLayoutPart($0).unsized(id: $0.id, cellID: $0.id, hides: $0.hides) }
    }

    /// Whether the piece is a button that leaves its row while its command
    /// can't run, or a group of nothing else.
    var hides: Bool { actions.map { !$0.cells.isEmpty && $0.cells.allSatisfy(\.hides) } ?? false }

    /// How many of its row's columns a control takes, a group those its
    /// buttons' arrangement was given; nil for a piece sized in units.
    var controlColumns: Int? {
        kind.controlUnits.map { isGroup ? max($0, units) : $0 }
    }

    /// The buttons the piece is or holds that leave their row while their
    /// commands can't run.
    var hidingButtons: [HidingButton] {
        let own = buttons.filter(\.hides).compactMap { button in
            button.part.command.map { HidingButton(id: button.id, command: $0) }
        }
        return own + (holds ?? []).filter(\.hides).map { HidingButton(id: $0.id, command: $0.command) }
    }

    // MARK: - Actions - Reading

    /// The button `id` of the group on its own, as a new piece `pieceID` with
    /// no size yet.
    func standing(_ id: UUID, as pieceID: UUID) -> LayoutPiece? {
        actions?.cells.first { $0.id == id }
            .map { BrowserLayoutPart($0).unsized(id: pieceID, cellID: $0.id, hides: $0.hides) }
    }

    /// Where the group holds its button `id`, which puts it back there.
    func place(of id: UUID) -> LayoutTarget? {
        guard let actions, let index = actions.cells.firstIndex(where: { $0.id == id }) else { return nil }
        return .layoutGroupTarget(LayoutGroupTarget(pieceID: self.id, index: index, split: actions.split))
    }

    /// Whether `id` names the piece, or a button it is or holds.
    func includes(_ id: UUID) -> Bool {
        self.id == id || actions?.cells.contains { $0.id == id } == true || holds?.contains { $0.id == id } == true
    }
}

extension LayoutHeldButton {
    /// What the button is to the person who placed it.
    var part: BrowserLayoutPart { BrowserLayoutPart(command) }
}
