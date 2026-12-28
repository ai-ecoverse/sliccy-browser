import Foundation
import Observation
import SwiftUI

/// What the editor of a wide window's layout is doing now, and the way every
/// change to that layout reaches the core.
@Observable
@MainActor
final class MobileLayoutEditorSession {
    // MARK: - Types

    /// The piece in a person's hand.
    struct Carried {
        let piece: LayoutPiece
        let size: CGSize
        /// Where on it the finger holds it.
        let grip: UnitPoint
    }

    /// The piece a person carries, over the window as it stood when they
    /// lifted it, so what moves out of the way never changes the aim.
    private struct Lift {
        let piece: LayoutPiece
        /// Whether it comes from the tray, so it stands nowhere yet.
        let isNew: Bool
        let drawn: StandTouchLayout
        /// Where it would land for now.
        var aim: TouchLayoutAim?
    }

    // MARK: - Static Variables

    /// The most a carried piece takes of the window, so a whole tab list
    /// doesn't hide where it goes.
    private static let mostCarried = CGSize(width: 320, height: 52)
    /// How far along a wide piece the finger may hold it.
    private static let furthestGrip: CGFloat = 0.92

    // MARK: - Variables

    private(set) var isActive = false
    /// Whether the editor shows the window as it stands with its sidebar
    /// hidden, so its bars can be arranged at their full width.
    private(set) var hidesSidebar = false
    /// The window as the editor's layer has it, for what takes the touches on
    /// the system's column from outside that layer.
    var ground: MobileLayoutGround?
    /// A width the editor settled the sidebar at, for the window to keep as
    /// its own.
    private(set) var settledSidebarWidth: CGFloat?
    /// How often the layout would not take a change, each of which shakes it.
    private(set) var refusals = 0
    /// How often the window was laid out anew, as one of the starting layouts.
    private(set) var fresh = 0
    /// The piece a person picked, which may since have left the layout.
    private(set) var selection: UUID?
    /// Every frame the picked piece is drawn at, as the system reports them.
    private(set) var pickedFrames: [CGRect] = []
    private(set) var carried: Carried?
    /// Where the finger that carries it is, as the window reads.
    private(set) var finger = CGPoint.zero
    /// The edge the layout counts the system's own column to, where the window
    /// has one, as the window was laid out last.
    @ObservationIgnored var columnEdge: LayoutEdge?
    /// The grabber of the picked piece, or the share line, under a finger.
    var hold: Hold?
    private var candidate: DeviceLayout?
    private var sizing: DeviceLayout?
    @ObservationIgnored private var lift: Lift?
    /// The layout a move or a new piece made, which leaves the sidebar as wide
    /// as it was.
    @ObservationIgnored private var placed: Int64?
    @ObservationIgnored private let frames = MobileLayoutFrames()
    /// The window as it was laid out last, and as its editor stands in it,
    /// which the core describes a piece by.
    @ObservationIgnored var window: TouchWindowFacts?
    @ObservationIgnored private var stage: (ground: MobileLayoutGround, mostPins: Int)?
    /// The button picked of a group or an address field, whose own settings
    /// show among the piece's.
    private(set) var button: UUID?
    /// Puts back the button carried in a group's picture, while one is.
    @ObservationIgnored var buttonReleaser: (() -> Void)?
    @ObservationIgnored let core: CrestCore

    /// The layout as the piece being carried, or the edge being sized, would
    /// leave it.
    var rendered: DeviceLayout? { candidate ?? sizing }

    /// Whether the picked piece itself is, rather than a button it holds,
    /// whose settings show instead.
    var isPieceWhole: Bool { button == nil || button == selection }

    /// The grabber a finger holds.
    var held: BrowserLayoutEditorGrip? {
        guard case .grip(let grip, _, _) = hold?.handle else { return nil }
        return grip
    }

    /// The device's layout, as the editor reads it.
    var map: MobileLayoutMap? { core.state.deviceLayout.map(MobileLayoutMap.init) }

    /// The picked piece and where it stands, while the layout holds it: at the
    /// size a finger is giving it, while one is.
    var picked: MobileLayoutMap.Place? {
        let map = drawnBySizing.map(MobileLayoutMap.init) ?? map
        return selection.flatMap { map?.place(of: $0) }
    }

    /// The layout as the finger on a piece's grabber would leave it.
    var drawnBySizing: DeviceLayout? { hold == nil ? nil : sizing }

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
    }

    // MARK: - Actions

    func begin() {
        guard !isActive else { return }
        settledSidebarWidth = nil
        hidesSidebar = false
        CrestMotion.perform(.chrome) { isActive = true }
    }

    /// Shows the window with its sidebar hidden, or with it back. A piece
    /// picked before may have gone out of sight, so it is let go.
    func toggleSidebar() {
        CrestMotion.perform(.chrome) {
            pick(nil)
            hidesSidebar.toggle()
        }
    }

    /// Brings the sidebar back for a piece that landed there, which stays
    /// picked.
    func showSidebar() {
        guard hidesSidebar else { return }
        CrestMotion.perform(.chrome) { hidesSidebar = false }
    }

    func end() {
        guard isActive else { return }
        cancel()
        hold = nil
        CrestMotion.perform(.chrome) {
            pick(nil)
            sizing = nil
            isActive = false
        }
        frames.clear()
    }

    /// Says that the layout would not take the last change, and why.
    func refuse(_ problem: LayoutProblem? = nil) {
        refusals += 1
        guard let problem else { return }
        AccessibilityNotification.Announcement(String(localized: problem.message)).post()
    }

    // MARK: - Actions - Measuring

    /// Keeps where `view` draws `piece`, or forgets it where it no longer
    /// does.
    func measure(_ frame: CGRect?, of piece: UUID, in view: UUID) {
        frames.keep(frame, of: piece, in: view)
        if piece == selection { pickedFrames = frames.all(of: piece) }
    }

    /// Keeps the `ground` the editor stands on, in a window of which no Space
    /// pins more than `mostPins`.
    func stand(on ground: MobileLayoutGround, mostPins: Int) {
        stage = (ground, mostPins)
    }

    /// What the core needs of the editor's window, once it has drawn.
    var editorFacts: TouchEditorFacts? {
        guard let map, let (ground, mostPins) = stage else { return nil }
        let standing = frames.standing(in: map, on: ground)
        let pins = BrowserPinnedTabReorderLayout(ids: []).applyingPreferences(width: .infinity, touch: true)
        return TouchEditorFacts(
            window: LayoutFrame(CGRect(origin: .zero, size: ground.size)), page: LayoutFrame(ground.page),
            tray: LayoutFrame(ground.tray), column: ground.systemColumn.map(LayoutFrame.init),
            frames: standing.frames.merging(standing.heldFrames) { piece, _ in piece }.map {
                TouchFrame(id: $0.key, frame: LayoutFrame($0.value))
            },
            readsRightToLeft: ground.readsRightToLeft, mostPins: mostPins,
            pinnedPitch: Double(pins.tileHeight + pins.tileSpacing), pinnedGap: Double(pins.tileSpacing),
            pinRows: LayoutEditFacts.current.pinRows)
    }

    // MARK: - Actions - Picking

    /// Picks the piece `id`, or none.
    func pick(_ id: UUID?) {
        selection = id
        button = nil
        pickedFrames = id.map(frames.all) ?? []
    }

    /// Picks the piece `id`, and the button `button` it is or holds.
    func pick(_ id: UUID?, button: UUID) {
        pick(id)
        self.button = id == nil ? nil : button
    }

    /// Picks what stands at `point`, or lets go of it when it was picked.
    func pick(at point: CGPoint, on ground: MobileLayoutGround) {
        guard let map else { return }
        let id = frames.standing(in: map, on: ground).piece(at: point)
        CrestMotion.perform(.selection) { pick(id == selection ? nil : id) }
    }

    // MARK: - Actions - Carrying

    /// Takes up what stands at `point`.
    func lift(at point: CGPoint, on ground: MobileLayoutGround) {
        guard let map else { return }
        let standing = frames.standing(in: map, on: ground)
        guard let id = standing.piece(at: point), let frame = standing.frames[id], let piece = map.place(of: id)?.piece
        else { return }
        lift(piece, isNew: false, from: frame, at: point)
    }

    /// Takes a new piece up from the tray, where `plate` draws it.
    func lift(_ offered: TouchLayoutPiece, from plate: CGRect, at point: CGPoint) {
        lift(offered.made(id: UUID()), isNew: true, from: plate, at: point)
    }

    private func lift(_ piece: LayoutPiece, isNew: Bool, from frame: CGRect, at point: CGPoint) {
        guard isActive, carried == nil, let layout = core.state.deviceLayout, let window, let facts = editorFacts
        else { return }
        lift = Lift(
            piece: piece, isNew: isNew, drawn: StandTouchLayout(layout: layout, facts: window, editor: facts))
        finger = point
        let grip = UnitPoint(
            x: min(max((point.x - frame.minX) / max(frame.width, 1), 0), Self.furthestGrip),
            y: min(max((point.y - frame.minY) / max(frame.height, 1), 0), 1))
        CrestMotion.perform(.dragPreview) {
            pick(nil)
            carried = Carried(
                piece: piece,
                size: CGSize(
                    width: min(frame.width, Self.mostCarried.width), height: min(frame.height, Self.mostCarried.height)),
                grip: grip)
        }
    }

    /// Follows the finger to `point`, and shows the layout as letting go there
    /// would leave it.
    func carry(to point: CGPoint) {
        guard let lift else { return }
        guard core.state.deviceLayout?.revision == lift.drawn.layout.revision else { return cancel() }
        finger = point
        guard
            let aim = try? core.query(
                AimTouchLayoutPiece(
                    drawn: lift.drawn, facts: .current, carried: lift.piece, isNew: lift.isNew,
                    pointer: CarryPoint(point), held: lift.aim?.edge))
        else { return }
        self.lift?.aim = aim
        // A place answered again may name what it makes anew, so the window
        // keeps the layout it shows.
        guard aim.target != lift.aim?.target else { return }
        CrestMotion.perform(.dragReorder) { candidate = aim.layout }
    }

    /// Puts the carried piece where it would land, or back where nothing takes
    /// it.
    func drop() {
        guard let lift else { return }
        CrestMotion.perform(.dragReorder) {
            if let target = lift.aim?.target {
                if place(lift.piece, at: target, from: lift.drawn.layout.revision) { pickDropped(lift.piece) }
            } else if let problem = lift.aim?.problem {
                refuse(problem)
                if !lift.isNew { pick(lift.piece.id) }
            }
            letGo()
        }
    }

    /// Puts the carried piece back.
    func cancel() {
        guard lift != nil else { return }
        CrestMotion.perform(.dragReorder) { letGo() }
    }

    private func letGo() {
        lift = nil
        carried = nil
        candidate = nil
    }

    /// Picks `piece` where it now stands: a piece of its own, or a button of
    /// the group or the address field that took it in.
    private func pickDropped(_ piece: LayoutPiece) {
        let pieces = shown.map { BrowserLayoutEdit.readingOrder(of: $0) } ?? []
        guard let id = names(of: piece).first(where: { id in pieces.contains { $0.includes(id) } }) else { return }
        pick(id)
    }

    /// Whether the carried piece would become the button `id` of a group or
    /// of the address field, which is then its place there.
    func lands(as id: UUID) -> Bool {
        carried.map { names(of: $0.piece).contains(id) } ?? false
    }

    /// What a layout finds `piece` by wherever it goes: the address field
    /// keeps the piece's own name for it, and a group its button's.
    private func names(of piece: LayoutPiece) -> [UUID] {
        [piece.id] + (piece.actions?.cells.map(\.id) ?? [])
    }

    // MARK: - Actions - Placing

    /// Adds a piece from the tray wherever the core first finds it room.
    func add(_ offered: TouchLayoutPiece) {
        let id = UUID()
        let edit = offered.added(id: id)
        guard let edited = tried(edit), edited.problem == nil,
            MobileLayoutMap(layout: edited.layout).place(of: id) != nil
        else { return refuse(tried(edit)?.problem) }
        CrestMotion.perform(.dragReorder) {
            guard change(edit) else { return }
            placed = core.state.deviceLayout?.revision
            pick(id)
        }
    }

    func remove(_ id: UUID) {
        CrestMotion.perform(.dragReorder) {
            if change(.removeLayoutPiece(RemoveLayoutPiece(id: id))) { pick(nil) }
        }
    }

    /// Draws the piece `id` as one of `kind`, where it stands.
    func replace(_ id: UUID, with kind: LayoutPieceKind) {
        CrestMotion.perform(.dragReorder) {
            _ = change(.replaceLayoutPiece(ReplaceLayoutPiece(id: id, kind: kind)))
        }
    }

    /// Every step the piece `id` could take without being carried.
    func steps(of id: UUID, joinsRows: Bool = true, direction: LayoutDirection) -> [MobileLayoutStep] {
        map?.steps(of: id, joinsRows: joinsRows, column: columnEdge, direction: direction) ?? []
    }

    /// Moves the piece `id` a step.
    func take(_ step: MobileLayoutStep, with id: UUID) {
        guard let piece = map?.place(of: id)?.piece else { return }
        var problem: LayoutProblem?
        for target in step.targets {
            guard let edited = tried(.moveLayoutPiece(MoveLayoutPiece(piece: piece, target: target))) else { continue }
            guard let broken = edited.problem else {
                return CrestMotion.perform(.dragReorder) { _ = place(piece, at: target) }
            }
            problem = problem ?? broken
        }
        refuse(problem)
    }

    private func place(_ piece: LayoutPiece, at target: LayoutTarget, from revision: Int64? = nil) -> Bool {
        guard change(.moveLayoutPiece(MoveLayoutPiece(piece: piece, target: target)), from: revision) else {
            return false
        }
        placed = core.state.deviceLayout?.revision
        return true
    }

    // MARK: - Actions - Sizing

    /// Shows the window as `edit`, which a finger on `edge` is still making,
    /// would leave it, and says how far that edge then reaches.
    func size(_ edge: LayoutEdge, by edit: LayoutEdit) -> CGFloat? {
        guard let shown = (sizing ?? core.state.deviceLayout).map(MobileLayoutMap.init), let edited = tried(edit),
            edited.problem == nil
        else { return nil }
        let next = MobileLayoutMap(layout: edited.layout)
        // An edge follows the finger, and jumps only as it opens, closes or
        // turns into a rail.
        let jumps =
            !edge.isSide || shown.isOpen(edge) != next.isOpen(edge) || shown.isRail(edge) != next.isRail(edge)
        if edited.layout != sizing {
            if jumps {
                CrestMotion.perform(.dragReorder) { sizing = edited.layout }
            } else {
                sizing = edited.layout
            }
        }
        return next.extent(of: edge)
    }

    /// Shows the window as `edit`, which a finger on a piece is still making,
    /// would leave it. False where the layout would not take it.
    func show(_ edit: LayoutEdit) -> Bool {
        guard let edited = tried(edit), edited.problem == nil else { return false }
        if edited.layout != sizing { CrestMotion.perform(.dragReorder) { sizing = edited.layout } }
        return true
    }

    /// Makes `edit`, which sized an edge or a piece, or leaves it as it was
    /// without one. False when nothing was made.
    func settle(by edit: LayoutEdit?) -> Bool {
        var isMade = false
        CrestMotion.perform(.dragReorder) {
            isMade = edit.map { change($0) } ?? false
            sizing = nil
        }
        return isMade
    }

    /// Whether `edit` would change the layout.
    func changes(_ edit: LayoutEdit) -> Bool {
        guard let edited = tried(edit), edited.problem == nil else { return false }
        return edited.layout != core.state.deviceLayout
    }

    /// Lays the window out anew with `preset`, which stands the sidebar at its
    /// own width again. A piece picked in the layout before is let go.
    func start(over preset: () -> Void) {
        CrestMotion.perform(.dragReorder) {
            pick(nil)
            preset()
            fresh += 1
        }
    }

    /// Has the window keep `width` for its sidebar.
    func keep(sidebarWidth width: CGFloat) {
        settledSidebarWidth = width
    }

    /// The same for a width the layout says now, unless a piece that moved is
    /// why.
    func follow(sidebarWidth width: CGFloat) {
        guard isActive, core.state.deviceLayout?.revision != placed else { return }
        keep(sidebarWidth: width)
    }

    // MARK: - Actions - Changing

    /// The device's layout as `edit` would leave it, and the rule that breaks,
    /// if any. Nothing changes.
    func tried(_ edit: LayoutEdit) -> LayoutEdited? {
        guard let layout = core.state.deviceLayout else { return nil }
        return try? core.query(EditDeviceLayout(layout: layout, edit: edit, facts: .current))
    }

    /// Makes `edit` to the device's layout. One begun over an earlier layout
    /// names that one's `revision`, and is refused if the layout has changed
    /// since. False when it was refused.
    @discardableResult
    func change(_ edit: LayoutEdit, from revision: Int64? = nil) -> Bool {
        send(from: revision) { ChangeDeviceLayout(edit: edit, facts: .current, expectedRevision: $0) }
    }

    /// Sends the change `intent` makes to the layout as the core holds it now,
    /// or as it was at `revision`. False when it was refused.
    @discardableResult
    func send(from revision: Int64? = nil, _ intent: (Int64) -> some Intent) -> Bool {
        guard let revision = revision ?? core.state.deviceLayout?.revision else { return false }
        do throws(Rejection) {
            _ = try core.send(intent(revision))
            return true
        } catch {
            refuse(error.layoutRefused?.problem)
            return false
        }
    }
}
