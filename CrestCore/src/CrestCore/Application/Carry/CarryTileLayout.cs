using CrestCore.Contracts;

namespace CrestCore.Application;

/// A list's tiles as a carry lays them out in the zone at `Bounds`: the tiles
/// that stay, in order, with the slot opened for a carried tab, in as many
/// columns as the zone's width and the person's choice allow, in exactly as
/// many as the list asks for, or in a bar's or rail's run.
internal sealed class CarryTileLayout {
    #region Static Variables

    /// The most tiles a line holds at a tab size of one, when the person
    /// leaves the count to the list.
    private const int AutomaticColumns = 4;

    /// The most tiles a line ever holds.
    private const int MostColumns = 6;

    /// The widest a list's tiles are laid out across.
    private const double MostWidth = 10_000;

    #endregion

    #region Variables

    /// Where the zone the tiles lay out in stands.
    internal LayoutFrame Bounds { get; }

    /// The height the zone keeps with no tile in it.
    internal double EmptyHeight { get; }

    /// The tiles left after the carry takes its own, in order, with null for
    /// the slot it opens.
    private readonly List<CarryRowId?> slots;

    private readonly CarryTiles tiles;
    private readonly int listed;
    private readonly double width;
    private readonly double tileHeight;
    private readonly double tileSpacing;
    private readonly bool fillsLastLine;

    /// A line holds as many tiles as the list asks for, however few there are,
    /// as a list of cards draws it.
    private readonly bool keepsColumns;

    /// How far apart two tiles of a line stand, and two lines of tiles.
    internal double Spacing => tileSpacing;

    internal double LineSpacing => tiles.Run is { } run && run.Lines > 1 ? run.LineSpacing : tileSpacing;

    /// How tall the tiles stand, which is nothing for a list with no tile or
    /// place to show.
    internal double Height {
        get {
            int spots = Spots;
            if (spots == 0) return 0;
            int columns = Columns;
            int lines = tiles.Run is { IsAcross: true, Lines: > 1 } run ? run.Lines : (spots + columns - 1) / columns;
            return (lines * tileHeight) + ((lines - 1) * LineSpacing);
        }
    }

    /// How wide the tiles stand: the zone's width, or as wide as a run across
    /// takes for its tiles.
    internal double Width =>
        tiles.Run is { IsAcross: true } run ? (Columns * (run.TileWidth + tileSpacing)) - tileSpacing : Bounds.Width;

    /// Whether the tiles stand in one line across that never wraps.
    internal bool StandsInOneLine => tiles.Run is { IsAcross: true, Lines: 1 };

    /// Whether every line holds a single tile.
    internal bool StandsInOneColumn => !StandsInOneLine && Columns == 1;

    /// The most tiles one line holds in the list's width.
    private int LineCapacity {
        get {
            int automatic = (int)Math.Round(AutomaticColumns / tiles.Scale, MidpointRounding.AwayFromZero);
            int preferred = Math.Clamp(tiles.PreferredColumns, 0, MostColumns);
            int requested = preferred == 0 ? Math.Clamp(automatic, 1, MostColumns) : Math.Clamp(preferred, 1, MostColumns);
            int fitting = Math.Max(1, (int)((width + tileSpacing) / (tiles.MinimumTileWidth + tileSpacing)));
            return Math.Min(requested, fitting);
        }
    }

    /// The most tiles the list holds, no more than a Space may pin, or null
    /// for no limit.
    private int? Capacity => tiles.Holds is { } holds && holds > 0
        ? Math.Min(tiles.Run is null ? holds * LineCapacity : holds, TabPlacement.PinnedCapacity) : null;

    /// The places the list shows: its tiles and the slot it opens, every place
    /// it holds when it shows them, or a place more than its tiles when it
    /// opens one.
    private int Spots => tiles.ShowsPlaces ? Math.Max(slots.Count, Capacity ?? 0)
        : tiles.OpensPlace ? Math.Max(slots.Count, listed + 1) : slots.Count;

    private int Columns {
        get {
            if (tiles.Run is { } run) return RunColumns(run);
            if (keepsColumns) return Math.Max(1, tiles.PreferredColumns);
            int capacity = LineCapacity;
            if (tiles.ShowsPlaces && tiles.Holds is not null) return capacity;
            if (Math.Clamp(tiles.PreferredColumns, 0, MostColumns) != 0) return Math.Min(Math.Max(slots.Count, 1), capacity);
            int count = Math.Max(1, slots.Count);
            int lines = (count + Math.Max(1, capacity) - 1) / Math.Max(1, capacity);
            return (count + lines - 1) / lines;
        }
    }

    #endregion

    #region Constructors

    /// The tiles `ids` laid out as `tiles` says in the zone at `bounds`,
    /// which keeps `emptyHeight` with none, leaving out `lifted` and opening a
    /// slot at `insertionIndex`, each line holding as many tiles as the list
    /// asks for when it `keepsColumns`.
    internal CarryTileLayout(IReadOnlyList<CarryRowId> ids, IReadOnlySet<CarryRowId> lifted, int? insertionIndex,
        CarryTiles tiles, LayoutFrame bounds, double emptyHeight, bool keepsColumns = false) {
        Bounds = bounds;
        EmptyHeight = emptyHeight;
        slots = [.. ids.Where(id => !lifted.Contains(id)).Select(id => (CarryRowId?)id)];
        if (insertionIndex is { } index) slots.Insert(Math.Clamp(index, 0, slots.Count), null);
        this.tiles = tiles;
        listed = ids.Count;
        width = double.IsFinite(bounds.Width) ? Math.Clamp(bounds.Width, 0, MostWidth) : 0;
        tileHeight = tiles.Run?.TileHeight ?? tiles.TileHeight;
        tileSpacing = tiles.Run?.Spacing ?? tiles.TileSpacing;
        fillsLastLine = tiles.FillsLastLine && !tiles.ShowsPlaces && tiles.Run is null;
        this.keepsColumns = keepsColumns;
    }

    #endregion

    #region Actions - Placing

    /// Where the tile `id` stands, or null when the carry holds it.
    internal LayoutFrame? Frame(CarryRowId id) => slots.IndexOf(id) is >= 0 and var index ? Frame(index) : null;

    /// Where every tile the carry leaves stands.
    internal IReadOnlyDictionary<CarryRowId, LayoutFrame> Frames() =>
        slots.Select((id, index) => (Id: id, Index: index)).Where(slot => slot.Id is not null)
            .ToDictionary(slot => slot.Id!, slot => Frame(slot.Index));

    /// Where the slot the carry opens stands, or null when it opens none.
    internal LayoutFrame? GapFrame() => slots.IndexOf(null) is >= 0 and var index ? Frame(index) : null;

    private LayoutFrame Frame(int index) {
        int count = slots.Count;
        int columns = Columns;
        int lastLineFirst = Math.Max(0, count - 1) / columns * columns;
        int tilesInLine = fillsLastLine && index >= lastLineFirst ? count - lastLineFirst : columns;
        double tileWidth = tiles.Run is { } run ? (run.IsAcross ? run.TileWidth : Bounds.Width)
            : Math.Max(0, (Bounds.Width - ((tilesInLine - 1) * tileSpacing)) / tilesInLine);
        return new(Bounds.X + (index % columns * (tileWidth + tileSpacing)),
            Bounds.Y + (index / columns * (tileHeight + LineSpacing)), tileWidth, tileHeight);
    }

    /// The columns a run lays its tiles in: one down a rail, every place
    /// across a bar's one line, or as many as fill its lines.
    private int RunColumns(CarryTileRun run) {
        int spots = Spots;
        if (!run.IsAcross) return 1;
        if (run.Lines <= 1) return Math.Max(spots, 1);
        return Math.Max(1, (Math.Max(spots, tiles.Holds ?? 0) + run.Lines - 1) / run.Lines);
    }

    #endregion
}
