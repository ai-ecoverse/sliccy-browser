using CrestCore.Contracts;

namespace CrestCore.Application;

/// Where a carry lands from where the pointer stands, among the zones a Space
/// shows: the zone it is over, or the nearest list within reach, and the
/// place among that list's rows it has passed.
internal sealed class CarryAim {
    #region Static Variables

    /// The share of a row's height in its middle that takes a carry into the
    /// row rather than beside it.
    internal const double NestBand = 0.5;

    /// How many rows tall a carried block must be for its moving edge, rather
    /// than the pointer, to pass the rows it crosses.
    internal const double TallRows = 1.5;

    #endregion

    #region Variables

    internal CarryLift Lift { get; }

    /// The Space the carry aims into.
    internal Guid SpaceId { get; }

    private readonly CarryScene scene;
    private readonly CarryLayout? layout;
    private readonly CarryTileLayout? tiles;
    private readonly IReadOnlyList<CarryCards> cards;
    private readonly IReadOnlyList<CarryZone> zones;
    private readonly Dictionary<CarryRowId, CarryRow> shown;
    private readonly CarryPoint pointer;
    private readonly CarryPoint probe;
    private readonly CarryPoint grab;
    /// The pointer has held still where it stands for a moment.
    private readonly bool rests;
    private readonly CarryTarget? previous;

    #endregion

    #region Constructors

    /// An aim of `lift` into `spaceId`, which last landed at `previous`, with
    /// the pointer at `pointer`, held still there when it `rests`, passing rows
    /// at `probe`, grabbed `grab` into its row, over `zones`, while `layout` makes room, `tiles` lays out the
    /// Space's tiles and `cards` each of its lists of cards.
    internal CarryAim(CarryLift lift, CarryScene scene, Guid spaceId, CarryTarget? previous, CarryPoint pointer, bool rests,
        CarryPoint probe, CarryPoint grab, CarryLayout? layout, CarryTileLayout? tiles, IReadOnlyList<CarryCards> cards,
        IReadOnlyList<CarryZone> zones) {
        Lift = lift;
        SpaceId = spaceId;
        this.scene = scene;
        this.layout = layout;
        this.tiles = tiles;
        this.cards = cards;
        this.zones = zones;
        shown = scene.Shown(spaceId).GroupBy(row => row.Key).ToDictionary(group => group.Key, group => group.First());
        this.pointer = pointer;
        this.probe = probe;
        this.grab = grab;
        this.rests = rests;
        this.previous = previous;
    }

    #endregion

    #region Actions - Aiming

    /// Where the carry lands: a zone that outranks the open room; the room
    /// itself while the probe is in it, held where it was laid out; the tile
    /// slot the pointer is over, held as it was; a zone the pointer itself
    /// nests in; or the zone the probe aims at.
    internal CarryTarget? Target(CarryTarget? gapTarget) {
        List<CarryZone> available = [.. zones.Where(zone => !zone.Frame.IsEmpty && AllowsNesting(zone))];
        var direct = Aimed(pointer, available);
        if (direct is not null && direct.Target.OutranksGap) return direct.Target.Aim(this, direct);
        if (layout?.GapFrame is { } gap && gap.Contains(probe.X, probe.Y)) return gapTarget ?? previous;
        if (tiles?.GapFrame() is { } slot && slot.Contains(pointer.X, pointer.Y)) return previous;
        var zone = (direct is not null && direct.Target.Nests ? direct : null) ?? Aimed(probe, available);
        return zone?.Target.Aim(this, zone);
    }

    /// The place among the rows of `section` the probe has passed, in the
    /// list `zone` draws. A row of a split stays out of its own split's list
    /// while the pointer is over the split.
    internal CarryTarget? InsertionTarget(CarrySection section, CarryZone zone) {
        if (section == Lift.Section && SpaceId == Lift.SpaceId && Row(Lift.Item.Row)?.Parent is { } parentId
            && Row(parentId) is { } parent && Placed(parent)?.Contains(pointer.X, pointer.Y) == true)
            return null;
        var ordered = CarryScene.Ordered(shown.Values
            .Where(row => row.Parent is null && row.Section == section && row.Holder == zone.Holder)
            .Select(row => (Row: row, Frame: Aligned(row)))
            .Where(placed => placed.Frame is not null).Select(placed => placed.Row with { Frame = placed.Frame! }));
        var rowIds = Lift.RowIds;
        List<CarryRow> candidates = [.. ordered.Where(row => !rowIds.Contains(row.Key))];
        List<CarryRow> others = [.. candidates.Where(row => row.Key != Lift.Item.Row)];
        var point = SteadyProbe(candidates);
        int index = others.TakeWhile(row => row.Arrangement.Passes(point, row.Frame)).Count();
        return new CarryInsert(section, index < others.Count ? others[index].Key : null, index, SpaceId, zone.Holder, zone.Arrangement);
    }

    /// The part of the tab row `drop` the pointer lights, among those the
    /// lift's drop targets offer, the row reached as `reach` says and
    /// standing where it rests if that closes the open room: in the cluster
    /// they float out in where the row is too short across for them, the
    /// one level with the pointer, or else across the row, or across all
    /// the parts of a chip in a line that runs across.
    internal CarryTarget? TabDropTarget(CarryTabDrop drop, CarryTabReach reach) {
        if (Row(drop.Row) is not { } row || (reach.ClosesRoom ? Resting(row) : Placed(row)) is not { } frame) return null;
        var parts = drop.Parts(Lift.Targets);
        if (parts.Count == 0) return null;
        var floats = scene.Float(row);
        if (floats.Parts(frame, parts.Count) is { } floating)
            return new CarryOnTab(drop.Row, parts, floats.Lit(floating, pointer), floating, OnCard: null) { ClosesRoom = reach.ClosesRoom };
        var across = row.Arrangement.RunsAcross ? PartsFrame(frame, row.Arrangement, scene.Metrics.PartsReach) : frame;
        return new CarryOnTab(drop.Row, parts, CarryTabDrop.PartAt(pointer.X, across.X, across.Width, parts.Count), Floating: null,
            OnCard: null) {
            ClosesRoom = reach.ClosesRoom,
        };
    }

    /// The landing among the cards of `section` that stand in `zone`, or null
    /// where rows do: the place the carry keeps open there while the pointer
    /// is over it, or the end past the last card. Over a card, the pointer lands
    /// the carry on the side of the card it is nearer in the room beside it and
    /// at its edges, which reach as far in as a row's. In its middle nothing
    /// changes until the pointer rests, which opens what the carry makes with
    /// the card. That stays open until the pointer leaves the parts, which
    /// reach further out than the middle.
    internal CarryTarget? CardTarget(CarrySection section, CarryZone zone) {
        if (cards.FirstOrDefault(list => list.Draws(section, SpaceId, zone.Holder)) is not { } list) return null;
        var at = list.Nearest(pointer, zone.Frame);
        if (list.HoldsOpen(at)) return list.Stay;
        if (list.CardAt(at) is not (var card, var frame)) return list.End;
        bool isOpen = previous?.LandingRow == card.Key;
        double edge = isOpen ? list.Zone.Arrangement.PartsEdge : (1 - NestBand) / 2;
        if (list.Depth(at, frame) < edge || Onto(card, frame, at, list.Zone) is not { } onto) return list.Beside(card, frame, at);
        return rests || isOpen ? onto : list.Stay;
    }

    /// What the carry makes with the card `card` at `frame`, `at` being where
    /// the pointer stands over it: a landing in the folder it shows, or around
    /// its tab or its split, on the part nearest the pointer; null where the
    /// lift's drop targets offer none.
    private CarryTarget? Onto(CarryRow card, LayoutFrame frame, CarryPoint at, CarryZone zone) {
        if (card.Key.Kind.OpensList) {
            CarryFolderZone folder = new(card.Key.Id);
            return folder.IsOffered(Lift.Targets, SpaceId) ? folder.Aim(this, zone) : null;
        }
        var drop = CarryTabDrop.In([.. shown.Values]).Select(offered => offered.Drop).FirstOrDefault(offered => offered.Row == card.Key);
        if (drop is null || !Lift.FoldsAround(drop.TabId) || drop.Parts(Lift.Targets) is not { Count: > 0 } parts) return null;
        var onCard = CarryCardParts.Opened(frame, zone.Arrangement.PartsEdge, parts);
        return new CarryOnTab(card.Key, parts, onCard.Nearest(at), Floating: null, onCard);
    }

    /// The slot among the cards the page shows for `spaceId` the pointer has
    /// passed, in the order the page reads them. A carry over the first half of
    /// a card lands before it and one over the second half after it: half across
    /// where the cards stand side by side, and half down where they stand one
    /// under another.
    internal CarryTarget? SplitInsertTarget(Guid spaceId) {
        LayoutFrame[] cards = [.. scene.Cards.Where(card => card.SpaceId == spaceId && !card.Frame.IsEmpty).Select(card => card.Frame)];
        if (cards.Length == 0) return null;
        var axis = Stacks(cards) ? CarryAxis.Down : CarryAxis.Across;
        return new CarryIntoSplit(spaceId, cards.OrderBy(axis.Start).TakeWhile(frame => axis.Along(pointer) > axis.Middle(frame)).Count());
    }

    /// Whether `cards` stand one under another, as a page too narrow for them
    /// side by side stands them: several, each below the end of the one above.
    private static bool Stacks(IReadOnlyList<LayoutFrame> cards) {
        LayoutFrame[] down = [.. cards.OrderBy(CarryAxis.Down.Start)];
        return down.Length > 1 && down.Zip(down.Skip(1)).All(pair => CarryAxis.Down.End(pair.First) <= CarryAxis.Down.Start(pair.Second));
    }

    /// How far into a row's edges its middle starts, for a row `length` long
    /// along its line.
    internal static double EdgeBand(double length) => length * (1 - NestBand) / 2;

    /// The middle of a row at `frame` along the line `arrangement` lays it
    /// out in, which takes a carry into it.
    internal static LayoutFrame NestingFrame(LayoutFrame frame, CarryArrangement arrangement) =>
        arrangement.Axis.Inset(frame, EdgeBand(arrangement.Axis.Length(frame)));

    /// Where the parts of a chip at `frame` lie along the line `arrangement`
    /// lays it out in: over the chip, and at least `reach` about its middle.
    internal static LayoutFrame PartsFrame(LayoutFrame frame, CarryArrangement arrangement, double reach) =>
        arrangement.Axis.Reaching(frame, reach);

    #endregion

    #region Actions - Ranking

    /// The zone among `available` a lift aims at from `point`: the most
    /// specific one over it that is no page, or else the nearest list within
    /// reach, or else the page it is over.
    private CarryZone? Aimed(CarryPoint point, IReadOnlyList<CarryZone> available) {
        List<CarryZone> usable = [.. available.Where(zone => zone.Target.Accepts(Lift) && Lift.Offers(zone))];
        CarryZone? innermost = null;
        foreach (var zone in usable.Where(zone => zone.Target.AimingFrame(zone.Frame, zone.Arrangement).Contains(point.X, point.Y)))
            if (innermost is null || IsLessSpecific(innermost, zone)) innermost = zone;
        if (innermost is not null && !innermost.Target.IsPage) return innermost;
        return NearestList(point, usable) ?? innermost;
    }

    /// The list beside `point` nearest before or after it along its line
    /// within reach, the pointer no further beside the line than the list
    /// reaches, the more specific of two as near.
    private static CarryZone? NearestList(CarryPoint point, IReadOnlyList<CarryZone> usable) {
        CarryZone? nearest = null;
        double nearestDistance = 0;
        foreach (var zone in usable) {
            if (zone.Target.Section is null) continue;
            var axis = zone.Arrangement.Axis;
            double beside = axis.CrossDistance(point, zone.Frame);
            if (beside > zone.Arrangement.ReachBeside) continue;
            double distance = axis.Distance(point, zone.Frame) + beside;
            if (distance > CarryArrangement.AimReach) continue;
            if (nearest is null || (distance == nearestDistance ? IsLessSpecific(nearest, zone) : distance < nearestDistance)) {
                nearest = zone;
                nearestDistance = distance;
            }
        }
        return nearest;
    }

    /// Whether `zone` yields to `other`: it is less specific, stands in fewer
    /// folders, or covers more.
    private static bool IsLessSpecific(CarryZone zone, CarryZone other) {
        if (zone.Target.Specificity != other.Target.Specificity) return zone.Target.Specificity < other.Target.Specificity;
        if (zone.Target.NestingDepth != other.Target.NestingDepth) return zone.Target.NestingDepth < other.Target.NestingDepth;
        return zone.Frame.Width * zone.Frame.Height > other.Frame.Width * other.Frame.Height;
    }

    /// Whether a folder carried down a column of its own Space may aim at
    /// `zone`'s list there: no deeper than it stood, and a level deeper for
    /// each indent the pointer moved past where it grabbed the folder.
    private bool AllowsNesting(CarryZone zone) {
        if (!Lift.Item.NestsByIndent || SpaceId != Lift.SpaceId || zone.Target.Section is not { } section
            || zone.Holder != Lift.Holder || Lift.Arrangement.Axis != CarryAxis.Down)
            return true;
        double start = (layout?.SourceFrame.X ?? 0) + grab.X;
        int extraDepth = Math.Max(0, (int)Math.Truncate((pointer.X - start) / scene.Metrics.FolderIndent));
        return FolderDepth(section) <= FolderDepth(Lift.Section) + extraDepth;
    }

    /// How many folders `section` stands in, as the rows in view show them.
    private int FolderDepth(CarrySection section) {
        HashSet<Guid> ancestors = [];
        var parent = section.ParentFolderId;
        while (parent is { } id && ancestors.Add(id)) parent = Row(new CarryRowId(SidebarRowKind.Folder, id))?.Section.ParentFolderId;
        return ancestors.Count;
    }

    /// The probe, held at a tall split's edge while it is in the split's
    /// middle beside the open room, so the split does not flip back and forth
    /// as it moves aside.
    private CarryPoint SteadyProbe(IReadOnlyList<CarryRow> candidates) {
        if (layout?.GapFrame is not { } gap) return probe;
        double rowHeight = scene.Metrics.RowHeight;
        var split = candidates.FirstOrDefault(row => row.Key.Kind.GroupsTabs && !row.Arrangement.PassesByPointer && row.Arrangement.Axis == CarryAxis.Down
            && row.Frame.Height > rowHeight * TallRows && row.Frame.Contains(probe.X, probe.Y));
        if (split is null) return probe;
        double edge = EdgeBand(rowHeight);
        if (probe.Y <= split.Frame.Y + edge || probe.Y >= split.Frame.MaxY - edge) return probe;
        return probe with { Y = gap.MidY < split.Frame.MidY ? split.Frame.Y : split.Frame.MaxY };
    }

    #endregion

    #region Mutators

    private CarryRow? Row(CarryRowId id) => shown.GetValueOrDefault(id);

    /// Where `row` stands once the rows make room, or null where the carry
    /// hides it.
    private LayoutFrame? Placed(CarryRow row) => layout is null ? row.Frame : layout.Frame(row);

    /// Where `row` rests: where it stands once the room the carry opens
    /// closes, or null where the carry hides it.
    private LayoutFrame? Resting(CarryRow row) => layout is null ? row.Frame : layout.Resting(row);

    /// Where `row` stands among the rows a carry passes: a tile where the
    /// Space's tile layout places it, any other row where it makes room, or
    /// null where the carry holds it.
    private LayoutFrame? Aligned(CarryRow row) =>
        row.Arrangement.OpensTileSlot && tiles is not null ? tiles.Frame(row.Key) : Placed(row);

    #endregion
}
