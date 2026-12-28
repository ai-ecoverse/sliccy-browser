import AppKit
import SwiftUI

/// The regions and pieces of the layout editor, drawn and moved by AppKit:
/// each region a section, each piece a cell on the grid, each button of a
/// group a cell of its own over the group's, and what is being carried
/// floating over them where it would land.
///
/// The canvas draws every piece where the core stands it, for the window's
/// layout and for each draft of it while a piece is carried or sized, and
/// moves them on Core Animation. Carrying a piece follows the pointer at the
/// display's full rate, the pieces making room for it glide on the render
/// server, and SwiftUI lays nothing out until the piece is put down. It
/// takes every press over a piece itself, so a piece answers the pointer as
/// one, and lets every other press through to the editor beneath it.
@MainActor
final class BrowserLayoutEditorCanvas: NSView {
    // MARK: - Types

    typealias PieceCell = BrowserLayoutEditorCell<BrowserLayoutEditorPieceContent>
    typealias SectionCell = BrowserLayoutEditorCell<Color>
    typealias Placement = BrowserLayoutEditorFrames.Placement
    typealias Tile = BrowserLayoutEditorTile
    /// Where a layout stands in the editor, a piece whose edge follows its
    /// grabber standing as long as it reaches.
    typealias Measuring = @MainActor (DeviceLayout, BrowserLayoutEditorFrames.Stretch?) -> Measure

    /// Where a layout stands in the editor: its plan, its regions, its pieces
    /// and the tiles that draw them.
    struct Measure {
        /// What the core was asked, which a piece picked up now aims over.
        let question: StandLayout
        let plan: BrowserLayoutPlan
        let frame: BrowserLayoutEditorFrame
        let frames: BrowserLayoutEditorFrames
        let tiles: [BrowserLayoutEditorTile]

        @MainActor init(
            question: StandLayout, plan: BrowserLayoutPlan, frame: BrowserLayoutEditorFrame,
            frames: BrowserLayoutEditorFrames
        ) {
            self.question = question
            self.plan = plan
            self.frame = frame
            self.frames = frames
            tiles = frames.placements.flatMap {
                BrowserLayoutEditorTile.tiles(of: $0, buttons: $0.buttons)
            }
        }

        /// The piece at `point`, or the button nearest it of the group there,
        /// so a press in a group with buttons is always on one of them.
        @MainActor func tile(at point: CGPoint) -> BrowserLayoutEditorTile? {
            guard let id = frames.placement(at: point)?.piece.id else { return nil }
            let tiles = tiles.filter { $0.placement.piece.id == id }
            return tiles.filter(\.isMember).min { $0.distance(to: point) < $1.distance(to: point) } ?? tiles.first
        }
    }

    /// What the canvas draws.
    struct Scene {
        /// Where a layout stands in the editor at the window's size and its
        /// sides' widths, which the canvas asks of each layout it draws.
        let measure: Measuring
        /// The piece picked.
        let selection: UUID?
        /// The button picked in it, where it is a group.
        let button: UUID?
        let takesChanges: Bool
        /// How each component stands down a sidebar, which a piece carried
        /// there or nowhere shows.
        let samples: BrowserLayoutComponentSamples
        let reduceMotion: Bool
        /// The way the window reads.
        let direction: LayoutDirection
        /// Whether a bar's or a side's edge follows the pointer, which the
        /// canvas follows at once; let go, the region glides to the rows or
        /// the width it keeps.
        var followsEdge = false

        /// The piece picked itself, which wears the ring and its grabbers: none
        /// while a button of it is picked, which is ringed instead.
        var ringed: UUID? { button == nil ? selection : nil }

        /// Whether `tile` is what is picked.
        func rings(_ tile: Tile) -> Bool {
            tile.isMember ? tile.piece.id == button : tile.placement.piece.id == ringed
        }
    }

    /// The stacking of the canvas's layers: the regions' sections, the cards
    /// widgets share, the pieces, the buttons over their groups, the piece
    /// carried and its buttons, then its badge, grabbers and caption. Set once
    /// per view, so nothing is moved between superviews while a piece is
    /// carried.
    enum Depth {
        static let section: CGFloat = -2
        static let piece: CGFloat = 0
        /// The selected piece, whose ring reaches past it over its
        /// neighbours.
        static let selected: CGFloat = 1
        /// A group's buttons, over the group's plate and any ring.
        static let member: CGFloat = 2
        static let landing: CGFloat = 5
        static let carried: CGFloat = 10
        static let carriedMember: CGFloat = 11
        static let chrome: CGFloat = 20
    }

    /// What draws each cell's content.
    struct Painter {
        /// Draws what a cell draws where a plan places its piece.
        typealias Piece = (Drawing, BrowserLayoutPlan) -> BrowserLayoutEditorPieceContent

        /// A piece as it stands in a form where a plan places it.
        let piece: Piece
        let badge: () -> BrowserLayoutEditorRemoveBadge
        let caption: (LocalizedStringResource?) -> BrowserLayoutEditorProblemCaption
        /// Names a piece, with the keys a button's command has now.
        let tooltip: @MainActor (LayoutPiece) -> CrestTooltipAnchorView
        /// Whether the canvas draws in a dark scheme.
        let isDark: Bool
        /// The Space's ink, which rings the selected piece.
        let ink: Color
    }

    /// What a piece's cell draws: the piece in its form, on the columns of
    /// the row it stands across.
    struct Drawing: Equatable {
        let piece: LayoutPiece
        /// Whether the piece is a button of a group.
        let isMember: Bool
        let form: BrowserLayoutPieceForm
        let line: BrowserLayoutGrid?
        /// How many of a bar's rows it stands across, and the band it stands
        /// in.
        let lines: Int
        let band: BrowserLayoutBand
        /// The size the piece lays itself out at, scaled down to fit the
        /// cell, or nil for the cell's own.
        let laidOut: CGSize?
        let followsPinnedTabs: Bool
        /// Whether the open tabs stand under the Space's title, which another
        /// piece naming the Space may hide.
        let showsSpaceTitle: Bool
        /// The buttons carried out of or into a field, which it leaves a gap
        /// for.
        let carried: Set<UUID>

        /// Whether it looks as `other` does, though it may read or act
        /// otherwise: a button as it joins a group or comes out of one, and a
        /// group whatever it holds. Nothing draws again for that while
        /// something is carried.
        func looks(like other: Drawing) -> Bool {
            guard piece.actions != nil, other.piece.actions != nil else { return self == other }
            guard !piece.isGroup, !other.piece.isGroup else { return piece.isGroup == other.piece.isGroup }
            return piece.part == other.piece.part && piece.hides == other.piece.hides && form == other.form
        }
    }

    /// A press on a piece, before it moves far enough to pick the piece up.
    private struct Press {
        /// The piece a click picks: the field, for a press on a button it
        /// holds.
        let id: UUID
        let point: CGPoint
        /// The button of a group or of an address field under the press, which
        /// a drag lifts out rather than the piece.
        var held: LayoutPiece?
        /// That button, which a click picks in the group's settings.
        var button: UUID?
    }

    // MARK: - Static Variables

    /// The widest and the tallest a carried piece draws under the pointer,
    /// small enough to aim between the pieces it passes whatever the size of
    /// the place it would land, which the pieces there open at full size
    /// and outline.
    private static let floatingWidest: CGFloat = 220
    private static let floatingTallest = BrowserLayoutPlan.unit * 4
    /// How thick the outline of where a carried piece would land draws.
    private static let landingBorder: CGFloat = 1.5
    /// The room between a piece and its size chip.
    static let chipGap: CGFloat = 8
    /// How far past its piece's corner the remove badge reaches.
    static let badgeReach: CGFloat = 11
    /// The room between the remove badge and the grabber below it, and from
    /// the ends of a group's edge to its grip.
    static let handleClearance: CGFloat = 2
    /// How far a grabber's drawing reaches past its line, for its shadow.
    static let gripOutset: CGFloat = 6
    /// How faint the selected piece's other grabbers draw while one is held.
    static let restingGripOpacity: CGFloat = 0.35
    /// The narrowest flexible space that shows a plate; narrower, it is the
    /// gap it keeps.
    private static let flexiblePlateWidth: CGFloat = 24
    /// The caption's height under the carried piece.
    private static let captionHeight: CGFloat = 26

    // MARK: - Variables

    let session: BrowserLayoutEditorSession
    var scene: Scene?
    var painter: Painter?
    /// Where the layout the canvas draws stands: the window's, or the one a
    /// piece is carried or sized in.
    var measure: Measure?
    /// The layout `measure` places.
    private var measured: DeviceLayout?
    /// How deep the bars stood when the canvas last drew them.
    private var drawnBars: (top: CGFloat, bottom: CGFloat)?
    /// The columns the sides laid their pieces out on when the canvas last
    /// drew them, and whether an edge followed the pointer.
    private var drawnColumns: (leading: LayoutGridFacts?, trailing: LayoutGridFacts?)?
    private var drewFollowing = false
    var cells: [Tile.ID: PieceCell] = [:]
    /// What each cell draws, so a cell redraws only when that changes:
    /// the piece, its form, and for the Space's open tabs down a side,
    /// whether its pinned tabs and its title stand above them.
    private var drawn: [Tile.ID: Drawing] = [:]
    /// Each region's section, by its edge or corner.
    private var sections: [String: SectionCell] = [:]
    var badge: NSHostingView<BrowserLayoutEditorRemoveBadge>?
    private var caption: NSHostingView<BrowserLayoutEditorProblemCaption>?
    /// The outline of where the carried piece would land.
    private var landing: SectionCell?
    /// The grabbers on the selected piece's edges and corner that move.
    var grips: [BrowserLayoutEditorGrip: NSHostingView<BrowserLayoutEditorGripMark>] = [:]
    /// The grabber under the pointer.
    var hoveredGrip: BrowserLayoutEditorGrip?
    var chip: NSHostingView<BrowserLayoutEditorSizeChip>?
    /// Where Grow stands in the chip.
    var growFrame: CGRect?
    var isGrowHovered = false
    /// The tiles carried, or settling where they were put down, each where it
    /// stands from the corner of the piece carried: the piece's own first,
    /// then a group's buttons.
    private(set) var floating: [(id: Tile.ID, frame: CGRect)] = []
    /// The piece under the pointer, and the tile of it that lights: the piece's
    /// own, or one button of a group.
    var hovered: UUID?
    var hoveredTile: Tile.ID?
    /// What names the tile under the pointer in Crest's own tooltip, and that
    /// tile.
    var tooltip: CrestTooltipAnchorView?
    var namedTile: Tile.ID?
    /// The grip that moves a whole group, and whether the pointer is over it.
    var moveGrip: NSHostingView<BrowserLayoutEditorGrabber>?
    var isMoveHovered = false
    private var press: Press?
    /// The piece whose size a grabber is dragging, and that grabber.
    var resizing: Placement?
    var resizingGrip = BrowserLayoutEditorGrip.run
    /// How far past the end of its run the grabber was pressed, which it
    /// keeps from the pointer as it is dragged.
    var gripOffset: CGFloat = 0
    /// The size the grabber last snapped to, so each snap ticks once: the
    /// size a piece whose edge follows the grabber keeps if let go.
    var snapped: LayoutPiece?
    /// How long the piece being sized stands while its edge follows the
    /// grabber, and how long it stood when the canvas last drew it.
    var stretch: BrowserLayoutEditorFrames.Stretch?
    var drawnStretch: BrowserLayoutEditorFrames.Stretch?
    /// Whether the grabber held is dragged past where the piece stops.
    var isAtLimit = false
    /// The line between the selected piece and the piece it grows beside,
    /// the one being dragged, the share it last snapped to, and the chip
    /// that reads it.
    var shareMark: NSView?
    var sharing: BrowserLayoutEditorShareLine?
    var snappedShare: LayoutShare?
    var shareChip: NSHostingView<BrowserLayoutEditorShareChip>?
    var isShareHovered = false
    /// The scheme the cells last drew in, so a change of it redraws them.
    private var drawnDark: Bool?
    private lazy var tracking = NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)

    override var isFlipped: Bool { true }

    /// Which way a layer's y runs against the canvas's own.
    private var layerDirection: CGFloat {
        convertToLayer(NSPoint(x: 0, y: 1)).y - convertToLayer(.zero).y
    }

    private var step: TimeInterval {
        BrowserStagePiece.frameStep(on: window?.screen)
    }

    // MARK: - Initializers

    init(session: BrowserLayoutEditorSession) {
        self.session = session
        super.init(frame: .zero)
        wantsLayer = true
        addTrackingArea(tracking)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    isolated deinit {
        session.follower = nil
        session.drafter = nil
        session.shaker = nil
        session.gripReleaser = nil
    }

    // MARK: - Actions - Updating

    /// Draws `scene`, as SwiftUI gives it: once the editor opens, and again
    /// only when the window's layout, its size or a side's width changes,
    /// never while a piece is carried.
    func update(_ scene: Scene, painter: Painter) {
        self.scene = scene
        self.painter = painter
        appearance = NSAppearance(named: painter.isDark ? .darkAqua : .aqua)
        session.follower = { [weak self] point in self?.follow(point) }
        session.drafter = { [weak self] in self?.redraft() }
        session.shaker = { [weak self] ids in self?.shake(ids) }
        session.gripReleaser = { [weak self] in self?.releaseGrip() ?? false }
        let redraws = drawnDark != painter.isDark
        drawnDark = painter.isDark
        place(redraws: redraws)
    }

    /// Shakes the pieces with `ids` where they show, as a drag meets what
    /// they keep, or only what they draw where `contents`. Reduce Motion
    /// keeps them still; the session's haptic says it.
    func shake(_ ids: [UUID], contents: Bool = false) {
        guard scene?.reduceMotion == false else { return }
        for tile in measure?.tiles ?? [] where ids.contains(tile.placement.piece.id) {
            cells[tile.id]?.shake(contents: contents)
        }
    }

    /// Draws the layout as the session drafts it now: the carried piece where
    /// it would land, or the sized piece at its size, its neighbours parting
    /// for it on the render server. Nothing here asks SwiftUI to lay out.
    private func redraft() {
        place(redraws: false)
    }

    /// Lays the session's layout out and moves every cell to where it now
    /// stands: gliding when the layout changed, standing at once when only
    /// the window or a side's width did.
    func place(redraws: Bool) {
        guard let scene, let painter, let layout = session.rendered else { return }
        let measure = scene.measure(layout, stretch)
        let frame = measure.frame
        let bars = (top: frame.rect(of: .top).height, bottom: frame.rect(of: .bottom).height)
        let columns = (leading: frame.columns(along: .leading), trailing: frame.columns(along: .trailing))
        // Let go, a region or a piece whose edge followed the pointer glides
        // to the size it keeps; while a side's edge follows it, its pieces
        // glide to each count of columns it comes to.
        let settles =
            (!scene.followsEdge && (drewFollowing || drawnBars.map { $0 != bars } ?? false))
            || (scene.followsEdge && drawnColumns.map { $0 != columns } ?? false)
            || (drawnStretch != nil && stretch == nil)
        let moves = (measured.map { $0 != layout } ?? false) || settles
        drawnBars = bars
        drawnColumns = columns
        drewFollowing = scene.followsEdge
        drawnStretch = stretch
        self.measure = measure
        measured = layout
        session.frames = measure.frames
        session.drawn = measure.question
        let isEditing = session.drag != nil || session.sizing != nil
        let spring: Spring? =
            scene.reduceMotion || !moves
            ? nil : isEditing ? CrestMotion.dragReorderSpring : CrestMotion.collectionSpring
        placeSections(measure, along: spring)
        // A piece being sized draws again at each size it snaps to, as the
        // window would; only a carried piece's neighbours keep what they draw.
        placeTiles(
            measure, scene: scene, painter: painter, redraws: redraws, holds: session.drag != nil, along: spring)
        placeFloating(measure, scene: scene, painter: painter)
        refreshHover()
        // The selected piece's grabbers and chip stand by it, wherever the
        // pointer is.
        placeGrips()
        placeChip()
        window?.invalidateCursorRects(for: self)
    }

    /// Each open region's section: a soft wash the region's plates rest on,
    /// deeper where the carried piece would land.
    private func placeSections(_ measure: Measure, along spring: Spring?) {
        var shown = Set<String>()
        let aim = session.drag.flatMap { $0.problem == nil ? $0.aim : nil }
        for (id, rect, isTargeted) in Self.sections(of: measure, aim: aim) {
            let frame = drawn(rect.shrunk(by: Self.sectionInset))
            // A side dragged closed leaves its section no room, and the
            // section goes with it.
            guard !frame.isEmpty else { continue }
            shown.insert(id)
            let fill = color(isTargeted ? CrestColor.hover : .primary.opacity(CrestOpacity.dropSlot))
            if let section = sections[id] {
                section.lie(at: frame, along: spring, step: step)
                section.tint(fill, animated: true)
                continue
            }
            let section = SectionCell(content: Color.clear)
            section.direction = layerDirection
            section.round(Self.sectionRadius)
            section.frame = frame
            section.layer?.zPosition = Depth.section
            section.tint(fill, animated: false)
            addSubview(section)
            sections[id] = section
            if spring != nil { section.enter(step: step, reducesMotion: false) }
        }
        for (id, section) in sections where !shown.contains(id) {
            section.leave(step: step)
            sections[id] = nil
        }
    }

    /// How far a piece's plate stands in from its cell, so two cells a
    /// gutter apart read as two plates.
    static let plateInset: CGFloat = 1
    /// How far a group's outline stands out from its buttons' plates, so it
    /// shows round a single one too.
    private static let groupOutset: CGFloat = 2
    /// How far a region's section stands in from the region's edges, so two
    /// side by side stand apart.
    private static let sectionInset: CGFloat = 2
    /// The section's corners, a card's, round the plates inside it.
    private static var sectionRadius: CGFloat { CrestRadius.card }

    /// The open regions of `measure`, by a name that stays while each stays
    /// open, and whether the carried piece would land in each.
    private static func sections(of measure: Measure, aim: LayoutAim?) -> [(String, CGRect, Bool)] {
        let frame = measure.frame
        let edges = LayoutEdge.all.filter { measure.plan.region(along: $0) != nil }
        let corners = frame.handledCorners.filter { frame.owners[$0]?.holdsPieces == true }
        return edges.map { ("\($0.tag)", frame.rect(of: $0), aim?.along == $0) }
            + corners.map { ("corner-\($0.tag)", frame.rect(of: $0), aim?.into == $0) }
    }

    private func placeTiles(
        _ measure: Measure, scene: Scene, painter: Painter, redraws: Bool, holds: Bool, along spring: Spring?
    ) {
        let carried = Set(session.drag?.piece.tileIDs ?? [])
        // A preset, or the default layout, gives every piece a new identity:
        // a piece the layout holds once keeps its cell, which
        // glides to where it now stands, rather than fading out while a
        // twin fades in.
        let placed = Set(measure.tiles.map(\.id))
        let afloat = Set(floating.map(\.id))
        var spare = Self.spares(
            in: cells.keys.filter { !placed.contains($0) && !carried.contains($0) && !afloat.contains($0) },
            pieces: drawn.mapValues(\.piece))
        for tile in measure.tiles where cells[tile.id] == nil && !tile.piece.isGroup {
            guard let old = spare.removeValue(forKey: tile.piece.part) else { continue }
            cells[tile.id] = cells.removeValue(forKey: old)
            drawn[tile.id] = drawn.removeValue(forKey: old)
        }
        for tile in measure.tiles {
            let id = tile.id
            let piece = tile.placement.piece
            let cell = cell(
                for: tile.piece, isMember: tile.isMember, form: tile.placement.form, line: tile.placement.line,
                lines: tile.placement.lines, band: tile.placement.band, in: measure.plan, painter: painter,
                redraws: redraws)
            // While a piece is carried or sized, what each piece draws keeps
            // its size, so nothing in it is laid out again as it moves; one
            // whose edge follows its grabber lays out every row it shows,
            // the edge covering those past it.
            cell.holdsContent = holds
            cell.heldHeight =
                stretch?.id == piece.id && !tile.isMember ? tile.placement.length(of: Int(piece.units)) : nil
            guard !carried.contains(id) else { continue }
            if let landed = floating.firstIndex(where: { $0.id == id }) {
                // Put down: it settles from where it floats into its place.
                floating.remove(at: landed)
                cell.elevate(false)
                cell.lie(
                    at: drawn(tile.frame), along: scene.reduceMotion ? nil : CrestMotion.dragReorderSpring,
                    step: step)
            } else if cell.superview == nil {
                cell.frame = drawn(tile.frame)
                addSubview(cell)
                if spring != nil { cell.enter(step: step, reducesMotion: scene.reduceMotion) }
            } else {
                // The piece being sized stands at each size at once, as its
                // edge follows the pointer; the others glide to make room.
                cell.lie(at: drawn(tile.frame), along: piece.id == resizing?.piece.id ? nil : spring, step: step)
            }
            tint(cell, for: tile, in: scene, animated: false)
        }
        for (id, cell) in cells where !placed.contains(id) && !carried.contains(id) {
            cell.leave(step: step)
            cells[id] = nil
            drawn[id] = nil
            floating.removeAll { $0.id == id }
        }
    }

    /// Of `ids` leaving the canvas, those of the pieces a layout holds once,
    /// by what they are.
    private static func spares(in ids: [Tile.ID], pieces: [Tile.ID: LayoutPiece]) -> [BrowserLayoutPart: Tile.ID] {
        var spares: [BrowserLayoutPart: Tile.ID] = [:]
        for id in ids {
            guard let piece = pieces[id], !piece.isGroup, piece.part.standsOnce else { continue }
            spares[piece.part] = id
        }
        return spares
    }

    /// The cell that draws `piece` as it stands in `form` where `plan`
    /// places it, on `line`'s columns across a row, made once, and drawn
    /// again only when what it draws changes: while something is carried,
    /// only when it would look otherwise. A group first made while a button is
    /// carried is only its plate until the button lands.
    func cell(
        for piece: LayoutPiece, isMember: Bool = false, form: BrowserLayoutPieceForm, line: BrowserLayoutGrid? = nil,
        lines: Int = 1, band: BrowserLayoutBand = .none, laidOut: CGSize? = nil, in plan: BrowserLayoutPlan,
        painter: Painter, redraws: Bool
    ) -> PieceCell {
        let id = piece.tileID
        let drawing = Drawing(
            piece: piece, isMember: isMember, form: form, line: line, lines: lines, band: band, laidOut: laidOut,
            followsPinnedTabs: piece.kind.role.countsTabRows && plan.followsPinnedTabs(piece),
            showsSpaceTitle: piece.kind.role.countsTabRows && plan.showsSpaceTitle,
            carried: piece.kind.holdsButtons ? session.drag?.carried(in: piece) ?? [] : [])
        let isCarrying = session.drag != nil
        let cell = cells[id] ?? makeCell(for: piece, form: form, id: id)
        let isEmptyGroup = piece.isGroup && piece.buttons.isEmpty
        cell.showsContent = !piece.isGroup || isEmptyGroup
        cell.ringsInside = isMember
        // The person's corners change while what the piece draws doesn't.
        cell.round(Self.plateRadius(of: piece.kind, in: form))
        cell.outline(isEmptyGroup ? color(painter.ink.opacity(CrestOpacity.border)) : nil)
        let known = drawn[id]
        let draws =
            redraws
            || known.map { isCarrying ? !$0.looks(like: drawing) : $0 != drawing }
                ?? (!isCarrying || cell.showsContent)
        guard draws else { return cell }
        cell.show(painter.piece(drawing, plan))
        cell.clipsContent = Self.clipsContent(of: piece)
        drawn[id] = drawing
        return cell
    }

    private func makeCell(for piece: LayoutPiece, form: BrowserLayoutPieceForm, id: Tile.ID) -> PieceCell {
        let cell = PieceCell(
            content: nil, plateInset: Self.plateInset, washOutset: piece.isGroup ? Self.groupOutset : 0)
        cell.clipsContent = Self.clipsContent(of: piece)
        cell.centersContent = piece.actions != nil
        cell.direction = layerDirection
        cells[id] = cell
        return cell
    }

    /// Whether `piece` draws nothing past its plate: any but a group, whose
    /// outline runs round its buttons' plates, and a button new files pile on,
    /// which draws their count over its corner, as the sidebar draws it.
    private static func clipsContent(of piece: LayoutPiece) -> Bool {
        !piece.isGroup && !piece.buttons.contains { $0.part.command?.button?.view.carriesNewFiles == true }
    }

    /// The corners of the plate under `kind` in `form`: the person's own
    /// where what it draws reaches the plate's edge in them, so neither shows
    /// past the other, and the editor's under anything else. The pinned tabs'
    /// and the open tabs' are their tiles' and chips' across a bar and down a
    /// rail; down a side the open tabs' are their rows', and the pinned tabs'
    /// as far out as the plate holds the tiles in. A field's are its own, and
    /// so are the widgets' card's down a side.
    static func plateRadius(of kind: LayoutPieceKind, in form: BrowserLayoutPieceForm) -> CGFloat {
        let role = kind.role
        let drawsTabs = role.standsAsPins || role.countsTabRows
        let drawsField =
            form == .column
            ? role.standsAsFieldInColumn || role.standsAsCard
            : form.isAcross && role.standsAsField && !role.standsAsCard
        guard drawsTabs || drawsField else { return BrowserLayoutPlan.plateRadius }
        if drawsTabs, form != .column { return max(0, BrowserLayoutPlan.chipRadius - plateInset) }
        let held = role.standsAsPins ? BrowserLayoutPlan.tileInset : 0
        return max(0, BrowserSidebarMetrics.layerCornerRadius() + held - plateInset)
    }

    /// The carried piece: over everything, no larger than aiming allows,
    /// the place it was picked up from under the pointer. A component
    /// carried down a wide side or nowhere shows itself as it starts down a
    /// sidebar, scaled down whole, as its tile shows it; anywhere else, and
    /// a command's button nowhere, it takes the shape of the place it would
    /// land, a button that of its cell in a group, or rests across a bar. A
    /// group brings its buttons along.
    private func placeFloating(_ measure: Measure, scene: Scene, painter: Painter) {
        guard let drag = session.drag else {
            caption?.isHidden = true
            placeLanding(nil, scene: scene, painter: painter)
            return
        }
        let piece = drag.piece
        let landing = drag.candidate == nil ? nil : measure.tiles.first { $0.id == piece.tileID }
        let placement = landing?.placement
        let showsSample =
            BrowserLayoutComponentSamples.standsInBothForms(piece.kind) && (placement?.form ?? .column) == .column
        let laidOut = showsSample ? scene.samples.columnSize(of: piece.kind) : nil
        let size =
            laidOut.map(Self.fittedSize)
            ?? Self.carriedSize(landing?.frame.size ?? restingSize(of: piece, in: measure))
        let form = showsSample ? .column : placement?.form ?? .bar
        let room = CGRect(origin: .zero, size: size)
        let members = measure.frames.buttons(
            of: piece, form: form, in: room, lines: placement?.lines ?? 1, sharesBar: placement?.sharesBar ?? false)
        let carried =
            [(piece: showsSample ? BrowserLayoutComponentSamples.columnPiece(like: piece) : piece, frame: room)]
            + members.map { (piece: $0.button, frame: $0.frame) }
        let origin = carriedOrigin(size, under: session.pointer, grab: drag.grab)
        let problem = drag.target == nil ? nil : drag.problem
        for (index, part) in carried.enumerated() {
            let isMember = index > 0
            let cell = cell(
                for: part.piece, isMember: isMember, form: form, line: placement?.line, lines: placement?.lines ?? 1,
                band: placement?.band ?? .none, laidOut: laidOut, in: measure.plan, painter: painter, redraws: false)
            cell.holdsContent = part.piece.actions != nil
            let frame = drawn(part.frame.offsetBy(dx: origin.x, dy: origin.y))
            let wasAfloat = floating.contains { $0.id == part.piece.tileID }
            cell.layer?.zPosition = isMember ? Depth.carriedMember : Depth.carried
            if cell.superview == nil {
                // Out of the tray: it grows in under the pointer.
                cell.frame = frame
                addSubview(cell)
                cell.enter(step: step, reducesMotion: scene.reduceMotion)
            } else if !wasAfloat || cell.frame.size != frame.size {
                cell.lie(at: frame, along: scene.reduceMotion ? nil : CrestMotion.dragReorderSpring, step: step)
            }
            cell.elevate(!isMember)
            cell.tint(
                color(isMember ? CrestColor.chromeSurface : CrestBrandTheme.flyout),
                border: isMember ? 0 : problem == nil ? CrestLayout.hairline : 1.5,
                borderColor: color(problem == nil ? CrestColor.subtleBorder : CrestColor.danger), animated: true)
            cell.ring(nil)
        }
        floating = carried.map { ($0.piece.tileID, $0.frame) }
        placeCaption(problem?.message, painter: painter)
        placeLanding(
            problem == nil && drag.target != nil ? landingFrame(of: piece, in: measure) : nil, scene: scene,
            painter: painter)
    }

    /// Where the carried `piece` would land in `measure`: its plate, its spot
    /// in a group, or the gap a field opens for it.
    private func landingFrame(of piece: LayoutPiece, in measure: Measure) -> CGRect? {
        measure.frames.landing?.shrunk(by: Self.plateInset) ?? measure.frames.button(piece.id)
    }

    /// Outlines `frame`, where the carried piece would land, in the Space's
    /// ink, gliding as the place moves; nil takes the outline away.
    private func placeLanding(_ frame: CGRect?, scene: Scene, painter: Painter) {
        guard let frame = frame.map(drawn) else {
            landing?.leave(step: step)
            landing = nil
            return
        }
        if let landing {
            landing.lie(at: frame, along: scene.reduceMotion ? nil : CrestMotion.dragReorderSpring, step: step)
            return
        }
        let outline = SectionCell(content: Color.clear)
        outline.direction = layerDirection
        outline.round(BrowserLayoutPlan.plateRadius)
        outline.frame = frame
        outline.layer?.zPosition = Depth.landing
        outline.tint(
            NSColor.clear.cgColor, border: Self.landingBorder, borderColor: color(painter.ink), animated: false)
        addSubview(outline)
        outline.enter(step: step, reducesMotion: scene.reduceMotion)
        landing = outline
    }

    private func placeCaption(_ message: LocalizedStringResource?, painter: Painter) {
        guard let message else {
            caption?.isHidden = true
            return
        }
        let content = painter.caption(message)
        let caption = caption ?? host(content)
        self.caption = caption
        caption.rootView = content
        caption.isHidden = false
        positionCaption()
    }

    /// A view that draws `content` over the canvas's pieces, which takes its
    /// frame from the canvas, or `reportsSize` for it.
    func host<Content: View>(_ content: Content, reportsSize: Bool = false) -> NSHostingView<Content> {
        let view = NSHostingView(rootView: content)
        view.sizingOptions = reportsSize ? [.intrinsicContentSize] : []
        view.safeAreaRegions = []
        view.wantsLayer = true
        view.layer?.zPosition = Depth.chrome
        addSubview(view)
        return view
    }

    // MARK: - Actions - Carrying

    /// Keeps the carried piece under the pointer at `point`.
    func follow(_ point: CGPoint) {
        guard let size = floating.first?.frame.size, let drag = session.drag else { return }
        let origin = carriedOrigin(size, under: point, grab: drag.grab)
        for tile in floating {
            cells[tile.id]?.follow(to: drawn(tile.frame.offsetBy(dx: origin.x, dy: origin.y)).origin)
        }
        positionCaption()
    }

    /// Where the corner of a piece `size` large stands with the place it was
    /// picked up from under `point`, the piece kept whole inside the canvas.
    private func carriedOrigin(_ size: CGSize, under point: CGPoint, grab: UnitPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x - grab.x * size.width, 0), max(0, bounds.width - size.width)),
            y: min(max(point.y - grab.y * size.height, 0), max(0, bounds.height - size.height)))
    }

    /// The size `piece` rests at across a bar, which it takes while carried
    /// where it would land nowhere.
    private func restingSize(of piece: LayoutPiece, in measure: Measure) -> CGSize {
        let units = piece.controlColumns ?? piece.kind.bar?.standard ?? piece.units
        return CGSize(
            width: BrowserLayoutGrid.standard.span(max(1, Int(units))),
            height: measure.frames.restingHeight(of: piece))
    }

    /// `size`, cut to no wider or taller than a carried piece draws under
    /// the pointer.
    private static func carriedSize(_ size: CGSize) -> CGSize {
        CGSize(width: min(size.width, floatingWidest), height: min(size.height, floatingTallest))
    }

    /// `size` scaled down whole to no wider or taller than a carried piece
    /// draws under the pointer.
    private static func fittedSize(_ size: CGSize) -> CGSize {
        let scale = min(1, floatingWidest / max(size.width, 1), floatingTallest / max(size.height, 1))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private func positionCaption() {
        guard let caption, !caption.isHidden, let id = floating.first?.id, let cell = cells[id] else { return }
        let frame = cell.frame
        caption.frame = CGRect(x: frame.midX - 200, y: frame.maxY + 8, width: 400, height: Self.captionHeight)
    }

    // MARK: - Actions - Input

    /// Takes presses over a piece, its badge and its grabbers, and lets every
    /// other press through to the editor beneath.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview, !isHidden else { return nil }
        return claims(read(convert(point, from: superview))) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func claims(_ point: CGPoint) -> Bool {
        guard let scene, scene.takesChanges, session.drag == nil else { return false }
        let chrome = [badgeRect, moveGripPlace?.hitRect, chipRect, shareLine?.hitRect()]
        if chrome.contains(where: { $0?.contains(point) == true }) { return true }
        if grip(at: point) != nil { return true }
        return measure?.frames.placement(at: point) != nil
    }

    override func mouseDown(with event: NSEvent) {
        let point = location(of: event)
        press = nil
        guard let scene, scene.takesChanges, session.drag == nil else { return }
        // A press with no move before it rests on what it presses.
        updateHover(at: point)
        if let id = hovered, badgeRect?.contains(point) == true, let placement = measure?.frames.placement(of: id) {
            session.remove(placement.piece)
            return
        }
        if let placement = grabbedPlacement, growRect?.contains(point) == true {
            session.toggleGrowth(of: placement.piece.id)
            return
        }
        if chipRect?.contains(point) == true { return }
        if let line = shareLine, line.hitRect().contains(point) {
            sharing = line
            snappedShare = line.share
            placeShareLine()
            return
        }
        if let group = movedPlacement, moveGripPlace?.hitRect.contains(point) == true {
            press = Press(id: group.piece.id, point: point)
            return
        }
        if let (placement, grip) = grip(at: point) {
            // Sizing a piece picks it, rather than a button of it.
            session.pick(placement.piece.id)
            resizing = placement
            resizingGrip = grip
            gripOffset = placement.form.isAcross ? point.x - placement.frame.maxX : point.y - placement.frame.maxY
            snapped = placement.piece
            isAtLimit = false
            placeGrips()
            return
        }
        if let hit = measure?.frames.heldButton(at: point) {
            press = Press(
                id: hit.field.piece.id, point: point,
                held: hit.held.part.unsized(id: hit.held.id, hides: hit.held.hides), button: hit.held.id)
            return
        }
        // A press on a button of a group is the button's: a drag takes it out,
        // and the group's grip, or its room while it is empty, moves the group.
        guard let tile = measure?.tile(at: point) else { return }
        press = Press(
            id: tile.placement.piece.id, point: point,
            held: tile.isMember ? tile.placement.piece.standing(tile.piece.id, as: UUID()) : nil,
            button: tile.isMember ? tile.piece.id : nil)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = location(of: event)
        if let resizing {
            size(resizing, by: resizingGrip, to: point)
            return
        }
        if let sharing {
            share(along: sharing, to: point)
            return
        }
        // Once lifted, the session follows the pointer to the release.
        guard let press, session.drag == nil, let measure,
            hypot(point.x - press.point.x, point.y - press.point.y) >= BrowserLayoutEditorSession.liftDistance,
            let piece = press.held ?? measure.frames.placement(of: press.id)?.piece
        else { return }
        self.press = nil
        setHovered(nil)
        setMoveHovered(false)
        session.lift(piece, at: point, pressedAt: press.point)
        session.move(to: point)
    }

    override func mouseUp(with event: NSEvent) {
        // A press that never lifted its piece picks it.
        if let press, session.drag == nil { session.pick(press.button ?? press.id) }
        press = nil
        if sharing != nil {
            sharing = nil
            snappedShare = nil
            session.endSizing()
            placeShareLine()
            refreshHover()
            return
        }
        guard resizing != nil else { return }
        resizing = nil
        isAtLimit = false
        // A piece whose edge followed the grabber keeps the nearest size,
        // and glides to it.
        if stretch != nil {
            stretch = nil
            if let snapped { draft(snapped) } else { place(redraws: false) }
        }
        snapped = nil
        session.endSizing()
        refreshHover()
    }

    /// Lets go of a piece's grabber, or the line between two, while the button
    /// is still down, so moving on sizes nothing until another press. Answers
    /// whether it held one.
    private func releaseGrip() -> Bool {
        guard resizing != nil || sharing != nil else { return false }
        resizing = nil
        sharing = nil
        snappedShare = nil
        snapped = nil
        isAtLimit = false
        if stretch != nil {
            stretch = nil
            place(redraws: false)
        }
        placeShareLine()
        return true
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(at: location(of: event))
    }

    override func mouseExited(with event: NSEvent) {
        guard resizing == nil else { return }
        setHovered(nil)
        setMoveHovered(false)
        name(nil)
    }

    /// Grow, Default Size and Remove, on a secondary click, and over a button
    /// of a group what takes it out.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let scene, scene.takesChanges, session.drag == nil,
            let tile = measure?.tile(at: location(of: event))
        else { return nil }
        return BrowserLayoutEditorPieceMenu(tile: tile, session: session)
    }

    private func location(of event: NSEvent) -> CGPoint {
        read(convert(event.locationInWindow, from: nil))
    }

    // MARK: - Actions - Reading

    /// Where `rect` draws. The layout counts from the window's leading edge,
    /// and AppKit from its left one.
    func drawn(_ rect: CGRect) -> CGRect {
        rect.mirrored(in: width, reading: scene?.direction ?? .leftToRight)
    }

    /// Where `point`, as AppKit gives it, stands in the layout.
    func read(_ point: CGPoint) -> CGPoint {
        point.mirrored(in: width, reading: scene?.direction ?? .leftToRight)
    }

    /// How wide the layout is drawn.
    var width: CGFloat { measure?.frame.size.width ?? bounds.width }

    // MARK: - Actions - Colors

    /// Tints `cell` as `tile` rests: on its plate, lifted by the pointer, and
    /// ringed while selected. The widget deck down a side is a card of its
    /// own, with no plate under it, and a group is only an outline round its
    /// buttons, lit while the carried piece would land in it. A button selected
    /// in a group is ringed in the group's place, within its own plate.
    func tint(_ cell: PieceCell, for tile: Tile, in scene: Scene, animated: Bool) {
        let placement = tile.placement
        let kind = placement.piece.kind
        let isGroup = tile.piece.isGroup
        let isSelected = scene.rings(tile)
        let isPlated =
            !isGroup && !(kind.role.standsAsCard && placement.form == .column)
            && (!kind.role.isEmptyRoom || placement.frame.width >= Self.flexiblePlateWidth)
        let isLit = isGroup ? session.drag?.target?.group == placement.piece.id : hoveredTile == tile.id
        let fill: CGColor =
            isLit ? color(CrestColor.hover) : isPlated ? color(CrestColor.chromeSurface) : NSColor.clear.cgColor
        cell.tint(
            fill, border: tile.holdsButtons ? CrestLayout.hairline : 0,
            borderColor: color(CrestColor.subtleBorder), animated: animated)
        cell.ring(isSelected ? color(painter?.ink ?? .primary) : nil)
        cell.layer?.zPosition = tile.isMember ? Depth.member : isSelected ? Depth.selected : Depth.piece
    }

    /// `color` as the canvas's appearance draws it.
    func color(_ color: Color) -> CGColor {
        var resolved = NSColor.clear.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            resolved = NSColor(color).cgColor
        }
        return resolved
    }
}
