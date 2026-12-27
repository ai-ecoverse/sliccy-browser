using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class CarryPass {
    #region Actions - Zones

    /// The zones of `spaceId` a carry may aim at, where they stand once the
    /// rows make room: each list of tiles or cards over the whole of its
    /// layout, one with none yet over the room it keeps for the first,
    /// every zone clipped to what its scroll region and viewport show, a list
    /// reaching past its sidebar's trailing edge, and the middle of each tab
    /// row in view whose holder offers its parts, a chip's reaching over all
    /// of its parts while the carry aims at them. A list of cards takes the
    /// carry over each card itself. Where the holder's parts
    /// wait for the pointer to rest, as parts that float out of a row too
    /// short for them always do, a tab's middle takes the carry only once the
    /// pointer rests over it, where the row is drawn or, where the open room
    /// now stands, where it rested before stepping aside, or while the carry
    /// already aims at its parts; floated parts then hold the carry over the
    /// whole row, and over their cluster and the gap between.
    private List<CarryZone> VisibleZones(Guid spaceId, CarryTileLayout? tiles, IReadOnlyList<CarryCards> cards) {
        List<CarryZone> result = [];
        foreach (var zone in scene.Zones) {
            if (zone.SpaceId is { } zoneSpaceId && zoneSpaceId != spaceId) continue;
            LayoutFrame? frame = cards.FirstOrDefault(list => ReferenceEquals(list.Zone, zone)) is { } list ? list.Bounds
                : zone.Target.Section is not null && zone.Arrangement.OpensTileSlot && tiles is not null
                && (zone.Frame == tiles.Bounds || zone.Frame.Intersects(tiles.Bounds))
                ? tiles.Bounds with { Height = Math.Max(tiles.Height, tiles.EmptyHeight) }
                : layout is null ? zone.Frame : zone.Target.Project(zone.Frame, zone, layout);
            if (frame is null) continue;
            if (zone.ScrollRegionId is { } regionId) {
                if (scene.ScrollRegion(regionId) is not { } region) continue;
                frame = frame.Intersection(region);
            }
            if (zone.ViewportId is { } viewportId) {
                if (scene.Viewport(viewportId) is not { } viewport) continue;
                frame = frame?.Intersection(viewport);
                if (frame is null || frame.IsEmpty) continue;
                if (zone.Target.Section is not null) frame = frame with { Width = viewport.MaxX + ExitBuffer - frame.X };
            }
            if (frame is null || frame.IsEmpty) continue;
            result.Add(zone with { Frame = frame });
        }
        foreach (var (drop, row) in CarryTabDrop.In(scene.Shown(spaceId))) {
            if (!row.Arrangement.OffersTabParts || row.Arrangement.HoldsCards || Placed(row) is not { } placed) continue;
            bool aimed = target?.TabDrop?.Row == drop.Row;
            var floats = scene.Float(row);
            var floating = floats.Parts(placed, drop.Parts(lift.Targets).Count);
            bool awaitsRest = floating is not null || row.Arrangement.PartsAwaitRest;
            if (awaitsRest && !rests && !aimed) continue;
            LayoutFrame? region = null;
            if (row.ScrollRegionId is { } regionId) {
                if (scene.ScrollRegion(regionId) is not { } shown) continue;
                region = shown;
            }
            bool open = aimed && floating is not null;
            LayoutFrame frame = !aimed ? CarryAim.NestingFrame(placed, row.Arrangement)
                : open ? placed
                : row.Arrangement.RunsAcross ? CarryAim.PartsFrame(placed, row.Arrangement, Metrics.PartsReach)
                : CarryAim.NestingFrame(placed, row.Arrangement);
            AddTabRowZone(result, new(drop, open ? CarryTabReach.Open : CarryTabReach.Drawn), row, frame, region, spaceId);
            if (open) AddTabRowZone(result, new(drop, CarryTabReach.Open), row, floats.Bridge(floating!), region: null, spaceId);
            if (awaitsRest && !aimed && RestingBand(row) is { } band)
                AddTabRowZone(result, new(drop, CarryTabReach.Resting), row, band, region, spaceId);
        }
        return result;
    }

    /// The middle of `row` where it rests, where the open room now stands
    /// since the row stepped aside for it, or null where the room stands
    /// elsewhere.
    private LayoutFrame? RestingBand(CarryRow row) {
        if (layout?.GapFrame is not { } room || layout.Resting(row) is not { } resting) return null;
        return CarryAim.NestingFrame(resting, row.Arrangement).Intersection(room);
    }

    /// Adds to `zones` the zone at `frame`, within `region` where one clips
    /// it, that takes a carry around a tab as `target` offers it, as the row
    /// `row` of `spaceId`.
    private static void AddTabRowZone(List<CarryZone> zones, CarryTabRowZone target, CarryRow row, LayoutFrame frame,
        LayoutFrame? region, Guid spaceId) {
        if ((region is null ? frame : frame.Intersection(region)) is not { IsEmpty: false } shown) return;
        zones.Add(new(target, shown, MinimumHeight: 0, spaceId, ScrollRegionId: null, ViewportId: null, row.Holder, row.Arrangement,
            Tiles: null, ArrivingLength: null));
    }

    #endregion

    #region Actions - Views

    /// The carry as views read it.
    private CarryState State() {
        var insertion = target?.Insertion;
        return new(pointer, direction, lifted, grab, carried, aimedSpaceId, target, gapTarget, layout, shape, lastShape, refusal,
            enteredPage, target?.TargetedFolderId, target?.TabDrop, target?.SplitInsertion, Pins(insertion),
            layout is null ? insertion is not null ? Shifts(insertion) : [] : Steps(), MarkSteps(),
            layout is null ? Marker(insertion) : null, Reservation(insertion), Landing(), refusal is null ? target?.Place(lift) : null);
    }

    /// Where a carry let go now settles: where its landing stands once the
    /// rows make room, or where the carried row stood while it aims at
    /// nothing. Null where a rule refuses the landing, and where it settles
    /// on no row, as on a Space or among the page's cards.
    private LayoutFrame? Landing() {
        if (refusal is not null) return null;
        return target is null ? scene.Row(lift.Item.Row, lift.SpaceId)?.Frame : target.Landing(this);
    }

    /// Where the room `insertion` opens stands: the gap a list that gives way
    /// opens, or the slot its Space's tiles or the list's cards open.
    internal LayoutFrame? Room(CarryInsert insertion) =>
        insertion.Arrangement.GivesWay ? layout?.GapFrame
            : insertion.Arrangement.OpensTileSlot ? TilesIn(insertion.SpaceId)?.GapFrame()
            : Cards(insertion.Section, insertion.SpaceId, insertion.Holder)?.Room;

    /// Where the row `id` of the Space the carry aims into stands once the
    /// rows make room, or null where it shows nowhere or the carry hides it.
    internal LayoutFrame? Settled(CarryRowId id) {
        if (scene.Row(id, aimedSpaceId ?? lift.SpaceId) is not { } row) return null;
        return Cards(row.Section, row.SpaceId, row.Holder) is { } cards ? cards.Frame(id) : Placed(row);
    }

    /// The cards of the list `section` of `spaceId` that `holder` drew, or
    /// null where it draws rows.
    private CarryCards? Cards(CarrySection section, Guid spaceId, Guid? holder) =>
        CardsIn(spaceId).FirstOrDefault(list => list.Draws(section, spaceId, holder));

    /// The slots the tiles of the Space the lift left, and of the Space it
    /// aims into, leave out and open.
    private IReadOnlyList<CarryPinSlots> Pins(CarryInsert? insertion) {
        List<Guid> spaceIds = [lift.SpaceId];
        if (insertion is not null && insertion.SpaceId != lift.SpaceId) spaceIds.Add(insertion.SpaceId);
        List<CarryPinSlots> result = [];
        foreach (var spaceId in spaceIds) {
            var (liftedIds, insertionIndex) = PinSlots(spaceId);
            if (liftedIds.Count > 0 || insertionIndex is not null) result.Add(new(spaceId, [.. liftedIds], insertionIndex));
        }
        return result;
    }

    /// The rows of the list a carry the core cannot lay out aims into, its
    /// own row left out, and the place in that list the carried row stood.
    private (IReadOnlyList<CarryRow> Candidates, int DraggedSlot) Order(CarryInsert insertion) {
        var ordered = scene.Run(insertion.Section, insertion.SpaceId, insertion.Holder);
        List<CarryRow> candidates = [.. ordered.Where(row => row.Key != lift.Item.Row)];
        int dragged = ordered.ToList().FindIndex(row => row.Key == lift.Item.Row);
        return (candidates, dragged < 0 ? candidates.Count : dragged);
    }

    /// How the rows of a list that gives way move aside for a carry the core
    /// cannot lay out, slot by slot.
    private IReadOnlyList<CarryRowShift> Shifts(CarryInsert insertion) {
        if (!insertion.Arrangement.GivesWay) return [];
        var (candidates, draggedSlot) = Order(insertion);
        var axis = insertion.Arrangement.Axis;
        bool across = axis == CarryAxis.Across;
        List<CarryRowShift> result = [];
        for (int index = 0; index < candidates.Count; index++) {
            int stood = index < draggedSlot ? index : index + 1, lands = index < insertion.Index ? index : index + 1;
            double moved = (lands - stood) * axis.Length(lifted);
            if (moved != 0) result.Add(new(candidates[index].Key, across ? moved : 0, across ? 0 : moved, Grows: 0));
        }
        return result;
    }

    /// The Spaces whose holders the carry moves rows in: the one it left,
    /// and the one it aims into.
    private IReadOnlyList<Guid> MovingSpaces =>
        aimedSpaceId is { } aimed && aimed != lift.SpaceId ? [lift.SpaceId, aimed] : [lift.SpaceId];

    /// How far each row in view of a holder whose rows step aside stands from
    /// where it was drawn once the rows make room, and how much longer it
    /// grows along its line. A row drawn inside another moves with it.
    private IReadOnlyList<CarryRowShift> Steps() {
        if (layout is null) return [];
        var spaceIds = MovingSpaces;
        List<CarryRowShift> result = [];
        foreach (var row in scene.Rows) {
            if (!row.Shown || row.Parent is not null || !row.Arrangement.StepsAside || !spaceIds.Contains(row.SpaceId)
                || layout.Frame(row) is not { } placed)
                continue;
            var axis = row.Arrangement.Axis;
            double x = placed.X - row.Frame.X, y = placed.Y - row.Frame.Y, grows = axis.Length(placed) - axis.Length(row.Frame);
            if (x != 0 || y != 0 || grows != 0) result.Add(new(row.Key, x, y, grows));
        }
        result.AddRange(spaceIds.SelectMany(CardsIn).SelectMany(list => list.Steps()));
        return result;
    }

    /// How far each mark a holder whose rows step aside draws among them
    /// stands from where it was drawn once the rows make room.
    private IReadOnlyList<CarryMarkShift> MarkSteps() {
        if (layout is null) return [];
        var spaceIds = MovingSpaces;
        List<CarryMarkShift> result = [];
        foreach (var mark in scene.Marks) {
            if (!mark.Arrangement.StepsAside || !spaceIds.Contains(mark.SpaceId)) continue;
            var placed = layout.Projected(mark.Frame, mark.Holder, mark.Arrangement, containsGap: false);
            double x = placed.X - mark.Frame.X, y = placed.Y - mark.Frame.Y;
            if (x != 0 || y != 0) result.Add(new(mark.Key, x, y));
        }
        return result;
    }

    /// Where the insertion line stands for a carry the core cannot lay out,
    /// in a list that gives way: before the row it lands before, after the
    /// last, or at the start of a list with no other row.
    private CarryAnchor? Marker(CarryInsert? insertion) {
        if (insertion is null || !insertion.Arrangement.GivesWay) return null;
        var (candidates, _) = Order(insertion);
        if (candidates.Count == 0) return new CarryInEmptyList();
        return insertion.Index < candidates.Count ? new CarryBeforeRow(candidates[insertion.Index].Key)
            : new CarryAfterRow(candidates[^1].Key);
    }

    /// The room a list running down reserves under its rows for a row
    /// arriving from another list, while the core cannot lay the carry out.
    private double Reservation(CarryInsert? insertion) =>
        layout is null && insertion is not null && (insertion.Section != lift.Section || insertion.SpaceId != lift.SpaceId)
            && !insertion.Arrangement.RunsAcross ? Math.Max(0, lifted.Height) : 0;

    #endregion
}
