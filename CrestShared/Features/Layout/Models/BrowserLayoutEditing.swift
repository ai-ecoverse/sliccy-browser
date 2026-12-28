import SwiftUI

/// An editor of the device's layout, by pointer or by touch, as its settings
/// read and change it. Every change is a named edit the core makes, so each
/// setting does the same in either.
@MainActor
protocol BrowserLayoutEditing: AnyObject {
    var core: CrestCore { get }
    /// The layout every window wears now.
    var shown: DeviceLayout? { get }
    /// How far a press on a button in a group's picture moves before it
    /// carries it.
    var liftDistance: CGFloat { get }
    /// Puts back the button carried in a group's picture, while one is.
    var buttonReleaser: (() -> Void)? { get set }

    /// What the editor calls `piece`, and says of it.
    func words(for piece: LayoutPiece) -> BrowserLayoutPieceWords
    /// Whether a person may take `piece` out of the layout.
    func mayRemove(_ piece: LayoutPiece) -> Bool

    /// How large a group's picture draws.
    var groupPictureSize: CGSize { get }
    /// Where the group `piece`'s buttons stand in it, in order, as parts of its
    /// width and height.
    func parts(of piece: LayoutPiece) -> [CGRect]
    /// Where `carried`, a button of the group `piece`, would go in a picture of
    /// it with the pointer at `point`, having last aimed at `last`. Nil where
    /// it goes beside it.
    func target(for carried: LayoutPiece, in piece: LayoutPiece, at point: CGPoint, after last: LayoutTarget?)
        -> LayoutTarget?

    /// Picks the piece `id`, or the address field or the group that holds the
    /// button `id`.
    func pick(_ id: UUID)
    /// Lets go of what is picked.
    func letGoOfPick()
    /// Has the core make `edit` to the shown layout, as a change Undo takes
    /// back.
    func apply(_ edit: LayoutEdit)
    /// Sends one change of how Crest looks or lays its windows out.
    func send(_ intent: some Intent)
    /// `layout` as `edit` leaves it, before the change is kept, and the rule
    /// that breaks, if any.
    func editing(_ edit: LayoutEdit, in layout: DeviceLayout) -> LayoutEdited
    /// The actions a layout may hold that `search` finds, by section, with
    /// the button that already runs each in the shown one.
    func actions(matching search: String) -> [LayoutActionSection]
    /// The settings of the piece `id` in the shown layout, as the core
    /// describes them where the editor stands it; nil before it has drawn.
    func description(of id: UUID) -> LayoutPieceDescription?
}

extension BrowserLayoutEditing {
    // MARK: - Actions - Changing

    /// Picks the button that runs `command`, once the layout holds it.
    func pick(_ command: BrowserCommand) {
        guard let shown else { return }
        let buttons = BrowserLayoutEdit.readingOrder(of: shown).flatMap(\.buttons)
        if let button = buttons.first(where: { $0.part.command == command }) { pick(button.id) }
    }

    /// Has the piece `piece` share its place with a new button that runs
    /// `command`, or stands one too many beside it, and picks the new one.
    func join(_ command: BrowserCommand, with piece: LayoutPiece) {
        apply(.joinLayoutAction(JoinLayoutAction(pieceID: piece.id, command: command, id: UUID())))
        pick(command)
    }

    /// Moves the button `id` to `index` among its group's.
    func reorder(_ id: UUID, to index: Int) {
        apply(.reorderLayoutAction(ReorderLayoutAction(cellID: id, index: index)))
    }

    /// Puts the button `id` of a group at `target`, in that group again or
    /// anywhere else.
    func move(_ id: UUID, to target: LayoutTarget) {
        apply(.takeOutLayoutAction(TakeOutLayoutAction(cellID: id, id: UUID(), target: target)))
    }

    /// The group `piece` with its button `id` at `target`, to draw before the
    /// button is let go.
    func group(_ piece: LayoutPiece, moving id: UUID, to target: LayoutTarget) -> LayoutPiece? {
        guard let shown else { return nil }
        let edit = LayoutEdit.takeOutLayoutAction(TakeOutLayoutAction(cellID: id, id: UUID(), target: target))
        return BrowserLayoutEdit.place(of: piece.id, in: editing(edit, in: shown).layout)?.piece
    }

    /// Arranges the group `piece`'s buttons as `split` says.
    func arrange(_ piece: LayoutPiece, as split: LayoutSplit) {
        apply(.splitLayoutActions(SplitLayoutActions(id: piece.id, split: split)))
    }

    /// Takes the button `id` out of its group, to a place of its own beside
    /// it.
    func takeOut(_ id: UUID) {
        apply(.takeOutLayoutAction(TakeOutLayoutAction(cellID: id, id: UUID(), target: nil)))
    }

    /// Takes the piece `id`, or the button `id` of a group or an address
    /// field, out of the layout.
    func remove(id: UUID) {
        apply(.removeLayoutPiece(RemoveLayoutPiece(id: id)))
    }

    /// Has `field` hold a new button that runs `command` at its start when
    /// `leads`, or else at its end, nearest the address.
    func hold(_ command: BrowserCommand, in field: LayoutPiece, leads: Bool) {
        apply(.holdLayoutButton(HoldLayoutButton(fieldID: field.id, command: command, id: UUID(), leads: leads)))
    }

    /// Stands the button `held` at its field's start when `leads`, or else
    /// at its end, floating over the address when `showsOnHover`.
    func set(_ held: LayoutHeldButton, leads: Bool, showsOnHover: Bool) {
        apply(.setLayoutHeldButton(SetLayoutHeldButton(id: held.id, leads: leads, showsOnHover: showsOnHover)))
    }

    /// Has the button `id`, on its own, in a group or held in a field, leave its row
    /// while it can't run when `hides`, or dim there again.
    func setHides(_ id: UUID, _ hides: Bool) {
        apply(.hideLayoutAction(HideLayoutAction(id: id, hides: hides)))
    }

    /// Makes `changes`, what a person did by the control of `setting`, in
    /// order, playing what the setting plays.
    func make(_ changes: [any Intent], of setting: LayoutPieceSetting) {
        let make = { for change in changes { self.send(change) } }
        if let motion = setting.motion { CrestMotion.perform(motion, make) } else { make() }
    }

    /// Keeps `piece` at the size it now has.
    func resize(_ piece: LayoutPiece) {
        apply(.sized(as: piece))
    }

    /// The actions `field` may still take a button for in the shown layout,
    /// by section, as the core offers them there: none while there is no
    /// layout to show.
    func offers(for field: LayoutPiece) -> [LayoutActionSection] {
        guard let shown else { return [] }
        return (try? core.query(OfferFieldButtons(layout: shown, fieldID: field.id)))?.sections ?? []
    }
}

extension LayoutEdit {
    /// The edit that sizes the piece `piece` names as it now stands: its
    /// units, whether it grows, and the columns it takes and leaves empty
    /// before it, and nothing else of it. One not sized `alongRun` keeps the
    /// units it has.
    static func sized(as piece: LayoutPiece, alongRun: Bool = true) -> LayoutEdit {
        .sizeLayoutPiece(
            SizeLayoutPiece(
                id: piece.id, units: alongRun ? piece.units : nil, grows: piece.grows, breadth: piece.breadth,
                lead: piece.lead))
    }
}
