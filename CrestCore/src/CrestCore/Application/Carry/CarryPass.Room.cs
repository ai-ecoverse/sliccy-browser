using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class CarryPass {
    #region Actions - Room

    /// Makes room for where the carry aims: the tile layouts it leaves and
    /// enters take their new heights, and a list it would land in opens a gap
    /// there. While the pointer is over the middle of a row it may land on,
    /// the gap stays beside that row, on the side the gap is on, so the row
    /// never moves out from under the pointer; a tab reached where its row
    /// rests closes the gap instead, which brings the row back under it. A
    /// list of cards keeps the place it opened until the carry leaves it.
    private void RefreshLayout() {
        if (layout is null) return;
        var next = layout.Holding(scene.Row(lift.Item.Row, lift.SpaceId)?.Frame ?? layout.SourceFrame);
        var insertion = refusal is null ? target?.Insertion : null;
        List<Guid> gridSpaces = [lift.SpaceId];
        if (insertion is not null && insertion.SpaceId != lift.SpaceId) gridSpaces.Add(insertion.SpaceId);
        List<CarryGrid> grids = [];
        foreach (var spaceId in gridSpaces) {
            if (TilesIn(spaceId) is not { } tiles) continue;
            bool resizes = (spaceId == lift.SpaceId && lift.Arrangement.OpensTileSlot)
                || (insertion?.SpaceId == spaceId && insertion.Arrangement.OpensTileSlot);
            grids.Add(new(tiles.Bounds, resizes ? Math.Max(tiles.EmptyHeight, tiles.Height) - tiles.Bounds.Height : 0));
        }
        next = next with { Grids = grids, Gap = null };
        var heldGapTarget = gapTarget;
        gapTarget = null;
        bool aimsAtCards = insertion?.Arrangement.HoldsCards == true || AimedCard is not null;
        if (refusal is not null || aimsAtCards) {
            if (refusal is null) gapTarget = insertion is not null ? target : KeptBeside(AimedCard, heldGapTarget);
            layout = next;
            return;
        }
        var gapInsertion = insertion;
        var gapInsertionTarget = target;
        if (target?.LandingRow is { } rowId && layout.GapFrame is { } gap && target.TabDrop?.ClosesRoom != true) {
            var spaceId = aimedSpaceId ?? lift.SpaceId;
            var row = scene.Row(rowId, spaceId);
            var frame = row is null ? null : Placed(row);
            if (frame is not null && row is not null && Beside(frame, row, gap)) {
                next = next with { Gap = layout.Gap };
                gapTarget = heldGapTarget;
            } else if (InsertionBeside(rowId, spaceId) is { } beside) {
                gapInsertion = beside;
                gapInsertionTarget = beside;
            } else {
                next = next with { Gap = layout.Gap };
                gapTarget = heldGapTarget;
            }
        }
        if (gapInsertion is not null && gapInsertion.Arrangement.GivesWay && Opened(gapInsertion, next) is { } opened) {
            next = next with { Gap = opened, GapLength = RoomLength(gapInsertion, next.SourceFrame) };
            gapTarget = gapInsertionTarget;
        }
        layout = next;
    }

    /// The card the carry lands on, or null while it lands on none.
    private CarryRow? AimedCard =>
        target?.LandingRow is { } id && scene.Row(id, aimedSpaceId ?? lift.SpaceId) is { Arrangement.HoldsCards: true } card ? card : null;

    /// The landing `held` open among the cards `card` stands among, or null
    /// where it holds none there.
    private static CarryTarget? KeptBeside(CarryRow? card, CarryTarget? held) =>
        held?.Insertion is { } open && card is not null && open.Section == card.Section && open.SpaceId == card.SpaceId
            && open.Holder == card.Holder ? held : null;

    /// Whether the open room at `gap` stands against `row`, which stands at
    /// `frame`, along their line: nearer either end of it than half the
    /// room's length.
    private bool Beside(LayoutFrame frame, CarryRow row, LayoutFrame gap) {
        if (layout?.Gap is not { } open || row.Holder != open.Holder || row.Arrangement.Axis != open.Arrangement.Axis) return false;
        var axis = open.Arrangement.Axis;
        return Math.Min(Math.Abs(axis.End(frame) - axis.Start(gap)), Math.Abs(axis.End(gap) - axis.Start(frame))) < axis.Length(gap) / 2;
    }

    /// How long the room `insertion` opens stands along its list: as long as
    /// the lifted row at `source`, or the rows of a lifted selection, where
    /// the list lays them out as they stood, and otherwise as long as a row
    /// arriving there stands, or a sidebar's row, for each row carried in.
    private double RoomLength(CarryInsert insertion, LayoutFrame source) {
        var axis = insertion.Arrangement.Axis;
        double? arriving = ArrivingLength(insertion);
        if (lift.Picks is null) return lift.Arrangement == insertion.Arrangement ? axis.Length(source) : arriving ?? Metrics.RowHeight;
        return carried.Sum(row => row.Arrangement == insertion.Arrangement ? axis.Length(row.Frame)
            : arriving ?? (row.Arrangement.GivesWay ? Metrics.RowHeight : Metrics.PreviewRowHeight));
    }

    /// How long a row carried in from another holder stands along the list
    /// `insertion` lands in, as its zone says, or null where its rows stand
    /// as tall as the sidebar's.
    private double? ArrivingLength(CarryInsert insertion) =>
        scene.Zones.FirstOrDefault(zone => zone.Target.Section == insertion.Section && zone.Holder == insertion.Holder
            && (zone.SpaceId is null || zone.SpaceId == insertion.SpaceId) && zone.ArrivingLength is not null)?.ArrivingLength;

    /// The gap `insertion` opens in its list as `next` lays the rows out:
    /// before the row it lands before, after the list's last, or in an empty
    /// list where its zone ends, or null where the list shows nowhere.
    private CarryGap? Opened(CarryInsert insertion, CarryLayout next) {
        var axis = insertion.Arrangement.Axis;
        List<CarryRow> candidates = [.. scene.Run(insertion.Section, insertion.SpaceId, insertion.Holder).Where(row => !next.Hides(row.Key))];
        CarryAnchor anchor;
        LayoutFrame frame;
        if (insertion.Before is { } beforeId && candidates.FirstOrDefault(row => row.Key == beforeId) is { } before) {
            anchor = new CarryBeforeRow(beforeId);
            frame = before.Frame;
        } else if (candidates.LastOrDefault() is { } last) {
            anchor = new CarryAfterRow(last.Key);
            frame = axis.Edge(last.Frame, axis.End(last.Frame));
        } else if (RestingZone(zone => zone.Target.Section == insertion.Section && zone.Holder == insertion.Holder, insertion.SpaceId,
            insertion.SpaceId == lift.SpaceId ? next.SourceFrame : ColumnFrame(insertion.SpaceId)) is { } zone) {
            anchor = new CarryInEmptyList();
            frame = axis.Edge(zone.Frame, axis.End(zone.Frame));
        } else {
            return null;
        }
        List<Guid> parents = [];
        var parent = insertion.Section.ParentFolderId;
        while (parent is { } id && !parents.Contains(id)) {
            parents.Add(id);
            parent = scene.Row(new CarryRowId(SidebarRowKind.Folder, id), insertion.SpaceId)?.Section.ParentFolderId;
        }
        return new CarryGap(insertion.Section, insertion.SpaceId, anchor, frame, parents, insertion.Holder, insertion.Arrangement);
    }

    /// The landing beside the row `rowId` on the side the open gap is on, or
    /// beside the split it is drawn in, which the lift's drop targets offer.
    private CarryInsert? InsertionBeside(CarryRowId rowId, Guid spaceId) {
        if (layout?.GapFrame is not { } gap || scene.Row(rowId, spaceId) is not { } row) return null;
        var item = row.Parent is { } parent ? scene.Row(parent, spaceId) ?? row : row;
        if (!item.Arrangement.GivesWay || Placed(item) is not { } frame) return null;
        List<CarryRow> candidates = [.. scene.Run(item.Section, spaceId, item.Holder)
            .Where(candidate => candidate.Key != lift.Item.Row && !rowIds.Contains(candidate.Key))];
        int position = candidates.FindIndex(candidate => candidate.Key == item.Key);
        if (position < 0) return null;
        var axis = item.Arrangement.Axis;
        bool inLine = layout.Gap is { } open && open.Holder == item.Holder && open.Arrangement.Axis == axis;
        int index = !inLine || axis.Middle(gap) < axis.Middle(frame) ? position : position + 1;
        CarryInsert beside = new(item.Section, index < candidates.Count ? candidates[index].Key : null, index, spaceId, item.Holder,
            item.Arrangement);
        return lift.Targets.Refusal is not null || beside.IsOffered(lift) ? beside : null;
    }

    /// The tiles of `spaceId` as the carry lays them out, in the zone of the
    /// list it lays out as tiles nearest the lifted row's column, or null
    /// where the Space shows none.
    private CarryTileLayout? TilesIn(Guid spaceId) {
        var column = spaceId == lift.SpaceId ? scene.Row(lift.Item.Row, spaceId)?.Frame ?? SourceFrame : ColumnFrame(spaceId);
        if (column.IsEmpty
            || RestingZone(zone => zone.Tiles is not null && zone.Target.Section is not null && zone.Arrangement.OpensTileSlot, spaceId,
                column) is not { } zone
            || zone.Tiles is not { } tiles || zone.Target.Section is not { } section)
            return null;
        var ordered = scene.Run(section, spaceId, zone.Holder);
        double emptyHeight = Math.Max(zone.MinimumHeight, ordered.Count == 0 ? zone.Frame.Height : 0);
        var (liftedIds, insertionIndex) = PinSlots(spaceId);
        return new CarryTileLayout([.. ordered.Select(row => row.Key)], liftedIds, insertionIndex, tiles, zone.Frame, emptyHeight);
    }

    /// The lists of `spaceId` drawn as cards, as the carry lays them out, each
    /// where it stands once the lists above it make room.
    private IReadOnlyList<CarryCards> CardsIn(Guid spaceId) {
        List<CarryCards> result = [];
        foreach (var zone in scene.Zones) {
            if (!zone.Arrangement.HoldsCards || zone.Tiles is not { } tiles || zone.Target.Section is not { } section
                || (zone.SpaceId is { } zoneSpaceId && zoneSpaceId != spaceId))
                continue;
            var bounds = layout?.Projected(zone.Frame, zone.Holder, zone.Arrangement, containsGap: false) ?? zone.Frame;
            result.Add(new(zone, section, tiles, spaceId, scene.Run(section, spaceId, zone.Holder),
                id => layout?.Hides(id) ?? hiddenRowIds.Contains(id), bounds, gapTarget?.Insertion));
        }
        return result;
    }

    /// The tiles of `spaceId` a carried tab leaves out, those of the Space it
    /// left, and the slot it opens where it aims into the Space's tiles.
    private (IReadOnlySet<CarryRowId> Lifted, int? InsertionIndex) PinSlots(Guid spaceId) {
        if (!lift.Item.TakesTileSlot) return (new HashSet<CarryRowId>(), null);
        bool leaves = lift.SpaceId == spaceId;
        int? insertionIndex = target?.Insertion is { } insertion && insertion.SpaceId == spaceId && insertion.Arrangement.OpensTileSlot
            && refusal is null ? insertion.Index : null;
        if (!leaves) return (new HashSet<CarryRowId>(), insertionIndex);
        return (new HashSet<CarryRowId>(rowIds) { lift.Item.Row }, insertionIndex);
    }

    /// The zone `matches` picks for a list of `spaceId`: of those in the
    /// column at `column`, or any where the column has none, the shortest.
    private CarryZone? RestingZone(Func<CarryZone, bool> matches, Guid spaceId, LayoutFrame column) {
        List<CarryZone> matching = [.. scene.Zones.Where(zone => matches(zone) && (zone.SpaceId is null || zone.SpaceId == spaceId))];
        List<CarryZone> inColumn = [.. matching.Where(zone => zone.Frame.MaxX > column.X && zone.Frame.X < column.MaxX)];
        return (inColumn.Count == 0 ? matching : inColumn).MinBy(zone => zone.Frame.Height);
    }

    /// Where the sidebar column of `spaceId` stands, or where the lifted row
    /// stood where none shows.
    private LayoutFrame ColumnFrame(Guid spaceId) => scene.ColumnOf(spaceId) ?? SourceFrame;

    /// Where `row` stands once the rows make room, or null where the carry
    /// hides it.
    private LayoutFrame? Placed(CarryRow row) => layout is null ? row.Frame : layout.Frame(row);

    #endregion
}
