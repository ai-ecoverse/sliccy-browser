using CrestCore.Contracts;

namespace CrestCore.Application;

/// The cards of one list as a carry lays them out: every card it does not
/// hold, in order, around the place the carry keeps open among them. The
/// platform draws each card where the list places it and moves it by how far
/// the core says it steps aside, so where a card is drawn and where it stands
/// are told apart here.
internal sealed class CarryCards {
    #region Variables

    /// The zone of the list, as the platform drew it.
    internal CarryZone Zone { get; }

    /// The place the carry has where no card moved for it: the one it holds
    /// open, or else its own in the list it left, or the end of any other.
    internal CarryInsert Stay { get; }

    /// The place after the last card.
    internal CarryInsert End => At(staying.Count);

    /// Where the list stands once the lists above it make room, as large as its
    /// cards and the open place take.
    internal LayoutFrame Bounds => placed.Bounds with { Width = placed.Width, Height = Math.Max(placed.Height, placed.EmptyHeight) };

    /// Where the place the carry holds open stands, or null while it holds
    /// none here.
    internal LayoutFrame? Room => placed.GapFrame();

    private readonly CarrySection section;
    private readonly Guid spaceId;
    private readonly CarryTileLayout placed;
    private readonly CarryTileLayout drawn;
    private readonly IReadOnlyDictionary<CarryRowId, LayoutFrame> frames;
    private readonly IReadOnlyList<CarryRow> staying;

    #endregion

    #region Constructors

    /// The cards `listed`, in order, of the list `section` of `spaceId` that
    /// `zone` draws as `tiles` says, standing at `bounds`, without those the
    /// carry `hides`, around the place `held` keeps open.
    internal CarryCards(CarryZone zone, CarrySection section, CarryTiles tiles, Guid spaceId, IReadOnlyList<CarryRow> listed,
        Func<CarryRowId, bool> hides, LayoutFrame bounds, CarryInsert? held) {
        Zone = zone;
        this.section = section;
        this.spaceId = spaceId;
        staying = [.. listed.Where(row => !hides(row.Key))];
        IReadOnlyList<CarryRowId> ids = [.. listed.Select(row => row.Key)];
        var open = held is not null && held.Section == section && held.SpaceId == spaceId && held.Holder == zone.Holder ? held : null;
        drawn = new(ids, new HashSet<CarryRowId>(), insertionIndex: null, tiles, bounds, zone.MinimumHeight, keepsColumns: true);
        placed = new(ids, ids.Where(hides).ToHashSet(), open?.Index, tiles, bounds, zone.MinimumHeight, keepsColumns: true);
        frames = placed.Frames();
        Stay = open ?? At(staying.Count < listed.Count ? listed.TakeWhile(row => !hides(row.Key)).Count() : staying.Count);
    }

    #endregion

    #region Actions - Finding

    /// Whether these are the cards of `list` that `holder` drew in `space`.
    internal bool Draws(CarrySection list, Guid space, Guid? holder) => section == list && spaceId == space && Zone.Holder == holder;

    /// Where the card `id` stands, or null for one the carry holds or another
    /// list draws.
    internal LayoutFrame? Frame(CarryRowId id) => frames.GetValueOrDefault(id);

    /// The point of the part of the list in view, `shown`, nearest `pointer`,
    /// so a carry beside the cards reads as over the nearest of them.
    internal CarryPoint Nearest(CarryPoint pointer, LayoutFrame shown) {
        var cards = placed.Bounds with { Width = placed.Width, Height = placed.Height };
        var view = shown.Intersection(cards) ?? cards;
        return new(Math.Clamp(pointer.X, view.X, view.MaxX), Math.Clamp(pointer.Y, view.Y, view.MaxY));
    }

    /// Whether `point` stands over the place the carry holds open, or the half
    /// of the room around it that is nearer it than the next card.
    internal bool HoldsOpen(CarryPoint point) => Room is { } room && Reaches(room, point);

    /// The card `point` stands over, or nearer than any other across the room
    /// between them, and where it stands; null over the open place, and past
    /// the last card.
    internal (CarryRow Row, LayoutFrame Frame)? CardAt(CarryPoint point) {
        if (HoldsOpen(point)) return null;
        foreach (var row in staying)
            if (frames.GetValueOrDefault(row.Key) is { } frame && Reaches(frame, point)) return (row, frame);
        return null;
    }

    private bool Reaches(LayoutFrame frame, CarryPoint point) =>
        CarryAxis.Across.Distance(point, frame) <= placed.Spacing / 2 && CarryAxis.Down.Distance(point, frame) <= placed.LineSpacing / 2;

    #endregion

    #region Actions - Landing

    /// How far into a card at `frame` the point `at` stands from the nearest of
    /// the edges the cards follow one another by, as a share of its width or
    /// height; less than nothing beside the card.
    internal double Depth(CarryPoint at, LayoutFrame frame) => Math.Min(Before(at, frame), After(at, frame));

    /// The place `at` stands nearest beside the card `row` at `frame`: before
    /// it from its leading edge and its top, and after it from the others.
    internal CarryInsert Beside(CarryRow row, LayoutFrame frame, CarryPoint at) {
        int position = staying.TakeWhile(other => other.Key != row.Key).Count();
        return At(Before(at, frame) <= After(at, frame) ? position : position + 1);
    }

    /// How far `at` stands into `frame` from its leading edge or its top.
    private double Before(CarryPoint at, LayoutFrame frame) => Nearer((at.X - frame.X) / frame.Width, (at.Y - frame.Y) / frame.Height);

    /// How far `at` stands into `frame` from its trailing edge or its bottom.
    private double After(CarryPoint at, LayoutFrame frame) =>
        Nearer((frame.MaxX - at.X) / frame.Width, (frame.MaxY - at.Y) / frame.Height);

    /// The nearer of an edge `across` and one `down`, of those a card has
    /// another beside: cards in one column pass top to bottom only, and cards
    /// in one line side to side only.
    private double Nearer(double across, double down) =>
        placed.StandsInOneLine ? across : placed.StandsInOneColumn ? down : Math.Min(across, down);

    /// The landing at the `index`th place among the cards that stay.
    private CarryInsert At(int index) =>
        new(section, index < staying.Count ? staying[index].Key : null, index, spaceId, Zone.Holder, Zone.Arrangement);

    #endregion

    #region Actions - Stepping aside

    /// How far each card stands from where the platform draws it, for those
    /// the open place moved.
    internal IEnumerable<CarryRowShift> Steps() {
        var stood = drawn.Frames();
        foreach (var (id, frame) in frames) {
            double x = frame.X - stood[id].X, y = frame.Y - stood[id].Y;
            if (x != 0 || y != 0) yield return new(id, x, y, Grows: 0);
        }
    }

    #endregion
}
