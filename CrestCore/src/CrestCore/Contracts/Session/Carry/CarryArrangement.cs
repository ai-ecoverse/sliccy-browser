using CrestCore.Application;

namespace CrestCore.Contracts;

/// How a holder lays out the rows it shows, which decides the order a carried
/// row passes them in, where it lands among them, and how they make room for
/// it. Every row and zone a platform registers for a carry says how the
/// holder that drew it arranges it, so one list may run down a sidebar and
/// across a bar at once. A sidebar arranges its pinned tabs as a `Grid` and
/// every other list as a `ListDown`, or its open tabs as `Cards`,
/// `CardsAcross` or a `Pile`; a layout's strips arrange their pins in one line of tiles and
/// their open tabs as chips.
///
/// An arrangement travels as its index in `All`, so `All` is append-only.
public sealed class CarryArrangement {
    #region Static Variables

    /// How far past a list's ends a pointer still aims into it, which a
    /// platform holds a carried tile to its sidebar for.
    public const double AimReach = 160;

    /// How far beside a line of chips a pointer still aims into it, as a
    /// sidebar's lists take a carry that far past their trailing edge.
    private const double ChipReach = 24;

    /// The share of a card at each of its edges that what a carry makes around
    /// the card leaves free, where a carry leaves it for the place beside the
    /// card.
    private const double CardEdge = 0.15;

    /// Rows one under another, as a sidebar's open and saved tabs. A row is
    /// passed once the pointer is below its middle, and the rows give way
    /// down their column as a carried row leaves or arrives, the platform
    /// laying them out again around the room the core opens.
    public static readonly CarryArrangement ListDown = new(name: "listDown", runsAcross: false, givesWay: true,
        restingShape: CarryShape.Row, axis: CarryAxis.Down, stepsAside: false, offersTabParts: true, partsAwaitRest: false,
        reachBeside: 0, partsEdge: 0,
        precedes: (first, second) => first.Y < second.Y, passes: (point, frame) => point.Y > frame.MidY);

    /// One line of tiles across, as pins in a bar. A tile is passed once the
    /// pointer is beyond its middle.
    public static readonly CarryArrangement StripAcross = new(name: "stripAcross", runsAcross: true, givesWay: false,
        restingShape: CarryShape.Tile, axis: CarryAxis.Across, stepsAside: false, offersTabParts: false,
        partsAwaitRest: false, reachBeside: ChipReach, partsEdge: 0, precedes: (first, second) => first.X < second.X, passes: (point, frame) => point.X > frame.MidX);

    /// Tiles across lines that wrap down, as a sidebar's pinned tabs. A tile
    /// is passed by a pointer below its line, or beyond its middle within it.
    public static readonly CarryArrangement Grid = new(name: "grid", runsAcross: true, givesWay: false,
        restingShape: CarryShape.Tile, axis: CarryAxis.Down, stepsAside: false, offersTabParts: false, partsAwaitRest: false,
        reachBeside: 0, partsEdge: 0,
        precedes: (first, second) => first.Y == second.Y ? first.X < second.X : first.Y < second.Y,
        passes: (point, frame) => point.Y > frame.MaxY || (point.Y >= frame.Y && point.X > frame.MidX));

    /// One line of tiles down, as pins in a rail. A tile is passed once the
    /// pointer is below its middle.
    public static readonly CarryArrangement LineDown = new(name: "lineDown", runsAcross: false, givesWay: false,
        restingShape: CarryShape.Tile, axis: CarryAxis.Down, stepsAside: false, offersTabParts: false, partsAwaitRest: false,
        reachBeside: 0, partsEdge: 0,
        precedes: (first, second) => first.Y < second.Y, passes: (point, frame) => point.Y > frame.MidY);

    /// Chips side by side, as a bar's open tabs. A chip is passed once the
    /// pointer is beyond its middle, and the chips step aside along their line
    /// as a carried chip leaves or arrives, each where the core places it; the
    /// middle of each tab's chip takes a carry around the tab once the pointer
    /// rests there, since a carry along the line crosses every chip's middle.
    public static readonly CarryArrangement ChipsAcross = new(name: "chipsAcross", runsAcross: true, givesWay: true,
        restingShape: CarryShape.Row, axis: CarryAxis.Across, stepsAside: true, offersTabParts: true, partsAwaitRest: true,
        reachBeside: ChipReach, partsEdge: 0,
        precedes: (first, second) => first.X < second.X, passes: (point, frame) => point.X > frame.MidX);

    /// Chips one under another, as a rail's open tabs. A chip is passed once
    /// the pointer is below its middle, and the chips step aside down their
    /// line as a carried chip leaves or arrives, each where the core places
    /// it; the middle of each tab's chip takes a carry around the tab once
    /// the pointer rests there, its parts floating out beside the chip.
    public static readonly CarryArrangement ChipsDown = new(name: "chipsDown", runsAcross: false, givesWay: true,
        restingShape: CarryShape.Row, axis: CarryAxis.Down, stepsAside: true, offersTabParts: true, partsAwaitRest: true,
        reachBeside: ChipReach, partsEdge: 0,
        precedes: (first, second) => first.Y < second.Y, passes: (point, frame) => point.Y > frame.MidY);

    /// Equal cards across lines that wrap down, each a tab, a split or a
    /// folder, as a sidebar draws its open tabs with pictures. The core places
    /// them with the tile layout, in as many columns as the list asks for, and
    /// each moves as far as the core says. A card moves out of the way as a
    /// carry reaches the side of it the carry would land on, and its middle
    /// takes the carry around the card once the carry pauses there.
    public static readonly CarryArrangement Cards = new(name: "cards", runsAcross: true, givesWay: false,
        restingShape: CarryShape.Row, axis: CarryAxis.Down, stepsAside: true, offersTabParts: true, partsAwaitRest: false,
        reachBeside: ChipReach, partsEdge: CardEdge, precedes: Grid.precedes, passes: Grid.passes);

    /// Equal cards in one line across that scrolls by itself, as a sidebar
    /// draws its open tabs with one card in the middle. They give way as
    /// `Cards` do, and the line still stands in the sidebar's column, so it
    /// moves down as the lists over it grow. The first card and the last rest
    /// far from the sides, so the room beside them aims into the line as far as
    /// the room over it does.
    public static readonly CarryArrangement CardsAcross = new(name: "cardsAcross", runsAcross: true, givesWay: false,
        restingShape: CarryShape.Row, axis: CarryAxis.Down, stepsAside: true, offersTabParts: true, partsAwaitRest: false,
        reachBeside: AimReach, partsEdge: CardEdge, precedes: StripAcross.precedes, passes: StripAcross.passes);

    /// Cards in one pile, each over all but the top of the one before it, as a
    /// sidebar draws its open tabs. What shows of each is a row of a
    /// `ListDown` and takes a carry as one does. Every card is as tall as a
    /// block of several rows, so a carried one passes the others where the
    /// pointer is, never by its own edge.
    public static readonly CarryArrangement Pile = new(name: "pile", runsAcross: false, givesWay: true,
        restingShape: CarryShape.Row, axis: CarryAxis.Down, stepsAside: false, offersTabParts: true, partsAwaitRest: false,
        reachBeside: 0, partsEdge: 0, precedes: ListDown.precedes, passes: ListDown.passes, passesByPointer: true);

    public static IReadOnlyList<CarryArrangement> All { get; } =
        [ListDown, StripAcross, Grid, LineDown, ChipsAcross, ChipsDown, Cards, CardsAcross, Pile];

    #endregion

    #region Variables

    public string Name { get; }

    /// The rows follow one another across before they move down, so an
    /// insertion line stands upright between them.
    public bool RunsAcross { get; }

    /// The rows give way along their line: a carried row's room closes where
    /// it left and opens where it would land. Other arrangements are tiles the
    /// core places with the tile layout, which makes its own room.
    public bool GivesWay { get; }

    /// The rows are cards, each edge of which takes a carry beside it and the
    /// middle of which opens on the card what the carry makes around it.
    public bool HoldsCards => PartsEdge > 0;

    /// The shape a carried tab rests in over the holder's rows.
    public CarryShape RestingShape { get; }

    /// The way the rows follow one another.
    internal CarryAxis Axis { get; }

    /// The rows step aside as far as the core says, rather than the platform
    /// laying them out again around the room the core opens.
    internal bool StepsAside { get; }

    /// The middle of each tab's row takes a carry around the tab, making a
    /// split or a folder with it.
    internal bool OffersTabParts { get; }

    /// A tab's parts open only once the pointer rests over its middle, as
    /// parts that float out of a row too short for them always do.
    internal bool PartsAwaitRest { get; }

    /// How far beside its line a list still takes a carry the pointer has
    /// taken past it.
    internal double ReachBeside { get; }

    /// The share of a card's width and height at each of its edges that the
    /// parts open on it leave free, or nothing for rows that are no cards.
    internal double PartsEdge { get; }

    /// A carried row passes the others where the pointer is, however tall it
    /// is. In other lists a block of several rows passes them by its edge.
    internal bool PassesByPointer { get; }

    /// The platform lays the rows out as tiles around the slot the core opens
    /// among them, as pinned tabs are.
    internal bool OpensTileSlot => !GivesWay && !StepsAside;

    private readonly Func<LayoutFrame, LayoutFrame, bool> precedes;
    private readonly Func<CarryPoint, LayoutFrame, bool> passes;

    #endregion

    #region Constructors

    private CarryArrangement(string name, bool runsAcross, bool givesWay, CarryShape restingShape, CarryAxis axis,
        bool stepsAside, bool offersTabParts, bool partsAwaitRest, double reachBeside, double partsEdge,
        Func<LayoutFrame, LayoutFrame, bool> precedes, Func<CarryPoint, LayoutFrame, bool> passes, bool passesByPointer = false) {
        Name = name;
        RunsAcross = runsAcross;
        GivesWay = givesWay;
        RestingShape = restingShape;
        Axis = axis;
        StepsAside = stepsAside;
        OffersTabParts = offersTabParts;
        PartsAwaitRest = partsAwaitRest;
        ReachBeside = reachBeside;
        PartsEdge = partsEdge;
        PassesByPointer = passesByPointer || partsEdge > 0;
        this.precedes = precedes;
        this.passes = passes;
    }

    #endregion

    #region Actions - Ordering

    /// Whether a row at `first` comes before one at `second` in the holder.
    internal bool Precedes(LayoutFrame first, LayoutFrame second) => precedes(first, second);

    /// Whether a carry at `point` has passed a row at `frame`, so it lands
    /// after it.
    internal bool Passes(CarryPoint point, LayoutFrame frame) => passes(point, frame);

    #endregion
}
