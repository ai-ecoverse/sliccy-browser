import AppKit
import SwiftUI

extension BrowserLayoutEditorCanvas {
    // MARK: - Actions - Hover

    func refreshHover() {
        if let window {
            updateHover(at: read(convert(window.mouseLocationOutsideOfEventStream, from: nil)))
        }
        // The piece under the pointer may be the same one, somewhere else.
        placeHandles()
    }

    func updateHover(at point: CGPoint) {
        name(session.drag == nil && resizing == nil ? measure?.tile(at: point) : nil)
        guard let scene, scene.takesChanges, session.drag == nil else {
            setHovered(nil)
            setMoveHovered(false)
            return
        }
        // The piece being sized keeps its badge, grabbers and chip, which
        // follow its edges as they snap.
        if resizing != nil {
            placeBadge()
            placeGrips()
            placeChip()
            return
        }
        setMoveHovered(moveGripPlace?.hitRect.contains(point) == true)
        if isMoveHovered {
            setShareHovered(false)
            setHovered(movedPlacement?.piece.id)
            setGrowHovered(false)
            setGripHovered(at: point)
            return
        }
        // The line between two growing pieces takes the pointer before
        // either piece.
        setShareHovered(shareLine?.hitRect().contains(point) == true)
        if isShareHovered {
            setHovered(nil)
            return
        }
        // The selected piece's chip stands outside it, and its own.
        if chipRect?.contains(point) == true {
            setHovered(nil)
            setGrowHovered(growRect?.contains(point) == true)
            return
        }
        // A grabber stands on the ring's line, past its piece's edge, the
        // badge on its corner, and a group's grip may stand further out.
        if let (placement, _) = grip(at: point) {
            setHovered(placement.piece.id)
            setGrowHovered(false)
            setGripHovered(at: point)
            return
        }
        if hovered != nil, badgeRect?.contains(point) == true || isOnWayToMoveGrip(point) {
            setHovered(hovered)
            setGrowHovered(false)
            setGripHovered(at: point)
            return
        }
        let tile = measure?.tile(at: point)
        setHovered(tile?.placement.piece.id, tile: tile?.id)
        setGrowHovered(false)
        setGripHovered(at: point)
    }

    /// Has the pointer's tooltip name `tile`, or nothing. The selected piece
    /// names itself in the settings column, and its chip stands by it, which a
    /// tooltip would cover. A group's buttons name themselves, and the group
    /// only while it holds none.
    func name(_ tile: Tile?) {
        let named = tile.flatMap { tile in
            tile.isMember || (!tile.holdsButtons && tile.placement.piece.id != scene?.selection) ? tile : nil
        }
        if named?.id != namedTile {
            namedTile = named?.id
            tooltip?.removeFromSuperview()
            tooltip = named.flatMap { painter?.tooltip($0.piece) }
            if let named, let tooltip {
                tooltip.frame = drawn(named.frame)
                // Past the group or the rail, so it covers no button beside
                // its own.
                let isRail = named.placement.form.isRail
                if isRail || named.isMember, let crowd = cells[named.placement.piece.tileID] {
                    tooltip.crowd = CrestTooltipCrowd(axis: isRail ? .horizontal : .vertical, over: crowd)
                }
                addSubview(tooltip, positioned: .below, relativeTo: nil)
            }
        } else if let named {
            tooltip?.frame = drawn(named.frame)
        }
    }

    /// Thickens the selected piece's grabber the pointer is over.
    private func setGripHovered(at point: CGPoint) {
        let over = grip(at: point).flatMap { $0.placement.piece.id == grabbedPlacement?.piece.id ? $0.grip : nil }
        guard over != hoveredGrip else { return }
        hoveredGrip = over
        placeGrips()
    }

    private func setGrowHovered(_ isHovered: Bool) {
        guard isHovered != isGrowHovered else { return }
        isGrowHovered = isHovered
        placeChip()
    }

    /// Rests the pointer on the piece `id`, or on nothing, lighting `tile`: one
    /// button of a group, or else the piece itself, which a group never does,
    /// as it only holds its buttons together.
    func setHovered(_ id: UUID?, tile: Tile.ID? = nil) {
        let tile = tile ?? id.flatMap { measure?.frames.placement(of: $0)?.piece.tileID }
        let lights = tile != hoveredTile
        let changed = id != hovered
        // The pointer moves far more often than what it is on changes.
        guard lights || changed else { return }
        hovered = id
        hoveredTile = tile
        if lights, let scene, let measure {
            for tile in measure.tiles where !floating.contains(where: { $0.id == tile.id }) {
                guard let cell = cells[tile.id] else { continue }
                tint(cell, for: tile, in: scene, animated: true)
            }
        }
        placeHandles()
        if changed { window?.invalidateCursorRects(for: self) }
    }

    /// Stands the badge, the grip, the grabbers and the chip by their pieces.
    func placeHandles() {
        placeBadge()
        placeGrips()
        placeChip()
    }

    private var hoveredPlacement: Placement? {
        hovered.flatMap { measure?.frames.placement(of: $0) }
    }

    /// Where the hovered piece's badge stands.
    var badgeRect: CGRect? { hoveredPlacement.flatMap(badgeRect(of:)) }

    /// Where the badge of the piece at `placement` stands while the pointer is
    /// on it: on its top trailing corner, far enough out to clear the icon of a
    /// group's smallest button, and kept inside the canvas.
    private func badgeRect(of placement: Placement) -> CGRect? {
        guard !placement.piece.kind.isRequired else { return nil }
        let size = BrowserLayoutEditorRemoveBadge.size
        return CGRect(
            x: min(placement.frame.maxX - size + Self.badgeReach, width - size - 1),
            y: max(1, placement.frame.minY - Self.badgeReach), width: size, height: size)
    }

    // MARK: - Actions - Moving a Group

    /// The group whose grip shows, which a drag of it moves whole: the one
    /// under the pointer, or else the one picked.
    var movedPlacement: Placement? {
        guard session.drag == nil, resizing == nil else { return nil }
        return [hovered, scene?.selection].lazy.compactMap { $0 }
            .compactMap { self.measure?.frames.placement(of: $0) }.first { $0.piece.isGroup }
    }

    /// Where that group's grip stands.
    var moveGripPlace: (frame: CGRect, hitRect: CGRect, way: CGRect)? {
        movedPlacement.flatMap { measure?.frames.moveGrip(of: $0) }
    }

    /// Whether the pointer at `point` is between the group it was on and that
    /// group's grip, over no other piece, so it reaches a grip that stands past
    /// the end of the group's edge.
    private func isOnWayToMoveGrip(_ point: CGPoint) -> Bool {
        guard let hovered, hovered == movedPlacement?.piece.id, measure?.frames.placement(at: point) == nil
        else { return false }
        return moveGripPlace?.way.contains(point) == true
    }

    func setMoveHovered(_ isHovered: Bool) {
        guard isHovered != isMoveHovered else { return }
        isMoveHovered = isHovered
        placeMoveGrip()
    }

    private func placeMoveGrip() {
        guard let frame = moveGripPlace?.frame else {
            moveGrip?.isHidden = true
            return
        }
        let content = BrowserLayoutEditorGrabber(
            isVertical: frame.height > frame.width, length: max(frame.width, frame.height), isHovered: isMoveHovered,
            isHeld: false)
        let grip = moveGrip ?? host(content)
        moveGrip = grip
        grip.rootView = content
        grip.frame = drawn(frame.insetBy(dx: -Self.gripOutset, dy: -Self.gripOutset))
        grip.isHidden = false
    }

    // MARK: - Actions - Grabbers

    /// The grabber that takes a press at `point`, and its piece's place:
    /// the selected piece's first, then those of the piece under the
    /// pointer, which resizes without being picked first.
    func grip(at point: CGPoint) -> (placement: Placement, grip: BrowserLayoutEditorGrip)? {
        for placement in [grabbedPlacement, hoveredPlacement].compactMap({ $0 }) {
            let ring = Self.ring(of: placement)
            let radius = Self.ringRadius(of: placement)
            if let grip = placement.grips.first(where: {
                $0.hitRect(of: placement, around: ring, radius: radius).contains(point)
            }) {
                return (placement, grip)
            }
        }
        return nil
    }

    /// The line of the ring round `placement`'s plate, where its grabbers
    /// stand.
    static func ring(of placement: Placement) -> CGRect {
        placement.frame.insetBy(dx: -ringLine, dy: -ringLine)
    }

    /// How round the corners of the ring round `placement`'s plate are
    /// along its line.
    private static func ringRadius(of placement: Placement) -> CGFloat {
        plateRadius(of: placement.piece.kind, in: placement.form) + PieceCell.ringGap + PieceCell.ringWidth / 2
    }

    /// How far past a piece's edge the line of the ring round its plate
    /// runs, where its grabbers stand.
    static var ringLine: CGFloat {
        PieceCell.ringGap + PieceCell.ringWidth / 2 - plateInset
    }

    private func placeBadge() {
        guard let rect = badgeRect, let painter else {
            badge?.isHidden = true
            return
        }
        let badge = badge ?? host(painter.badge())
        self.badge = badge
        badge.frame = drawn(rect)
        badge.isHidden = false
    }

    /// The piece whose grabbers show: the one being sized, or the ringed one
    /// where it takes more than one size.
    var grabbedPlacement: Placement? {
        guard let id = resizing?.piece.id ?? scene?.ringed,
            let placement = measure?.frames.placement(of: id), !placement.grips.isEmpty
        else { return nil }
        return placement
    }

    /// Draws the grabbers on the selected piece's edges and corner that
    /// move, on the line of the ring round its plate: an edge's along its
    /// straight run, clear of the corner's, and below the remove badge on
    /// the corner above it. While one is held, the others fade.
    func placeGrips() {
        placeShareLine()
        placeMoveGrip()
        let placement = session.drag == nil ? grabbedPlacement : nil
        let offered = placement?.grips ?? []
        let corners = BrowserLayoutEditorGrip.Corners(
            leading: offered.contains(.leadingCorner), trailing: offered.contains(.corner))
        for grip in BrowserLayoutEditorGrip.all {
            guard let placement, offered.contains(grip),
                let path = path(of: grip, on: placement, beside: corners)
            else {
                grips[grip]?.isHidden = true
                continue
            }
            let isHeld = resizing != nil && resizingGrip == grip
            let frame = path.boundingRect.insetBy(dx: -Self.gripOutset, dy: -Self.gripOutset)
            let mark = BrowserLayoutEditorGripMark(
                path: path.offsetBy(dx: -frame.minX, dy: -frame.minY), isHovered: hoveredGrip == grip,
                isHeld: isHeld, isAtLimit: isHeld && isAtLimit)
            let view = grips[grip] ?? host(mark)
            grips[grip] = view
            view.rootView = mark
            view.frame = drawn(frame)
            view.alphaValue = resizing == nil || isHeld ? 1 : Self.restingGripOpacity
            view.isHidden = false
        }
    }

    /// The line `grip` draws on `placement`'s piece, an edge's kept below
    /// the remove badge on the corner above it.
    private func path(
        of grip: BrowserLayoutEditorGrip, on placement: Placement, beside: BrowserLayoutEditorGrip.Corners
    ) -> Path? {
        let isUnderBadge = !grip.isCorner && grip.movesTrailing(placement) && hovered == placement.piece.id
        return grip.path(
            of: placement, around: Self.ring(of: placement), radius: Self.ringRadius(of: placement), beside: beside,
            below: isUnderBadge ? badgeRect.map { $0.maxY + Self.handleClearance } : nil)
    }

    /// Where the selected piece's size chip stands: past the side of the
    /// piece that faces the page, or under the piece down a rail and where
    /// that would cover the editor's own text; below a piece in a bar along
    /// the window's top, and above one along its bottom.
    var chipRect: CGRect? {
        guard grabbedPlacement != nil, let chip, !chip.isHidden else { return nil }
        return drawn(chip.frame)
    }

    /// Where Grow stands on the selected piece's chip.
    var growRect: CGRect? {
        guard chipRect != nil, let chip, let growFrame else { return nil }
        return drawn(growFrame.offsetBy(dx: chip.frame.minX, dy: chip.frame.minY))
    }

    func placeChip() {
        guard let placement = grabbedPlacement, session.drag == nil else {
            chip?.isHidden = true
            growFrame = nil
            return
        }
        // The piece at its size now, the draft's while a grabber is held:
        // its columns across a wide side, and its units along its run.
        let span = placement.span
        let canGrow = span?.grows ?? false
        // A piece whose edge follows its grabber names the size it keeps.
        let sized = stretch?.id == placement.piece.id ? snapped ?? placement.piece : placement.piece
        // Pins past a piece's size stand it larger, which the chip reads;
        // while a grabber is held it names the size the piece would keep.
        let units = span.flatMap { span -> Int? in
            guard span.maximum > span.minimum || placement.holdsPins else { return nil }
            guard placement.holdsPins, resizing == nil else { return Int(sized.units) }
            return placement.standingUnits
        }
        // A piece that takes both rows of its bar reads its columns by its
        // rows, as one down a wide side does.
        let byRows = placement.lines > 1 && units != nil
        let content = BrowserLayoutEditorSizeChip(
            units: byRows ? placement.lines : units,
            columns: byRows ? units : placement.columns == nil ? nil : placement.columnCount, canGrow: canGrow,
            grows: placement.piece.grows, isAcross: placement.form.isAcross, isGrowHovered: isGrowHovered,
            isAtLimit: resizing != nil && isAtLimit, placesGrow: { [weak self] in self?.growFrame = $0 })
        if !canGrow { growFrame = nil }
        let chip = chip ?? host(content, reportsSize: true)
        self.chip = chip
        chip.rootView = content
        let size = chip.intrinsicContentSize
        let frame = placement.frame
        let gap = Self.chipGap
        var origin: CGPoint
        if placement.form.isAcross, !placement.form.isInSide {
            let below = frame.midY < bounds.midY
            // Clear of the grabber on the bar's inner edge.
            let center = CGPoint(x: frame.midX, y: frame.midY)
            let bar = measure.flatMap { measure in
                [LayoutEdge.top, .bottom].map(measure.frame.rect(of:)).first { $0.contains(center) }
            }
            let clearance = BrowserLayoutEditorGrabber.hoverThickness / 2 + gap
            let y =
                below
                ? max(frame.maxY + gap, (bar?.maxY ?? 0) + clearance)
                : min(frame.minY - gap, (bar?.minY ?? bounds.maxY) - clearance) - size.height
            origin = CGPoint(x: frame.midX - size.width / 2, y: y)
        } else {
            // Past a side, clear of its width grip, rather than over the
            // pieces under a row.
            let reach = placement.reach.insetBy(dx: -BrowserLayoutPlan.sideInset, dy: 0)
            let after = frame.midX < bounds.midX
            origin = CGPoint(
                x: after ? reach.maxX + 2 * gap : reach.minX - 2 * gap - size.width, y: frame.midY - size.height / 2)
            let coversTray = measure?.frame.tray.intersects(CGRect(origin: origin, size: size)) == true
            if placement.form.isRail || coversTray {
                // Under the piece, clear of its grabber, rather than beside
                // the side over the editor's own controls; over it where the
                // window ends first.
                let clearance = BrowserLayoutEditorGrabber.hoverThickness / 2 + gap
                let below = frame.maxY + clearance
                let y = below + size.height <= bounds.maxY - 4 ? below : frame.minY - clearance - size.height
                origin = CGPoint(x: frame.midX - size.width / 2, y: y)
                // Within the side where it fits, since a chip wider than a
                // piece at the side's end would reach those controls too.
                if size.width <= reach.width {
                    origin.x = min(max(origin.x, reach.minX), reach.maxX - size.width)
                }
            }
        }
        origin.x = min(max(origin.x, 4), bounds.maxX - size.width - 4)
        origin.y = min(max(origin.y, 4), bounds.maxY - size.height - 4)
        chip.frame = drawn(CGRect(origin: origin, size: size))
        chip.isHidden = false
    }

    override func resetCursorRects() {
        if let line = shareLine { addCursorRect(drawn(line.hitRect()), cursor: line.cursor) }
        if let rect = growRect { addCursorRect(drawn(rect), cursor: .pointingHand) }
        if let grip = moveGripPlace { addCursorRect(drawn(grip.hitRect), cursor: .openHand) }
        // The corner's last, so it wins where it meets an edge's.
        for placement in [hoveredPlacement, grabbedPlacement].compactMap({ $0 }) {
            let ring = Self.ring(of: placement)
            let radius = Self.ringRadius(of: placement)
            for grip in placement.grips.reversed() {
                addCursorRect(
                    drawn(grip.hitRect(of: placement, around: ring, radius: radius)),
                    cursor: grip.cursor(for: placement))
            }
        }
    }
}
