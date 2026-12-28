namespace CrestCore.Contracts;

/// How the buttons one piece holds divide it: each split holds how it
/// arranges each number of them, so nothing asks which split a piece has. The
/// split a person chose stays with the piece where a place or a number of
/// buttons can't draw it, and draws again where they can. The device store
/// spells a split as its `Name`, so a name never changes, and a split travels
/// as its index in `All`, so `All` is append-only.
public sealed class LayoutSplit {
    #region Static Variables

    /// Side by side: two, a tall one before two, or two over two.
    public static readonly LayoutSplit Columns = new(name: "columns", title: "Columns", offeredFrom: 2, offeredTo: 4, arrangements: [
        LayoutCellArrangement.Whole, LayoutCellArrangement.LeftAndRight, LayoutCellArrangement.LargeFirst, LayoutCellArrangement.TwoByTwo
    ]);

    /// One over another: two, or a wide one over two. Four are as in columns.
    public static readonly LayoutSplit Rows = new(name: "rows", title: "Rows", offeredFrom: 2, offeredTo: 3, arrangements: [
        LayoutCellArrangement.Whole, LayoutCellArrangement.TopAndBottom, LayoutCellArrangement.LargeOnTop, LayoutCellArrangement.TwoByTwo
    ]);

    /// Three across. Two are as in columns, and four stand better on their
    /// own, so it is offered for three only.
    public static readonly LayoutSplit Line = new(name: "line", title: "Three Across", offeredFrom: 3, offeredTo: 3, arrangements: [
        LayoutCellArrangement.Whole, LayoutCellArrangement.LeftAndRight, LayoutCellArrangement.ThreeAcross, LayoutCellArrangement.TwoByTwo
    ]);

    /// Two over one another before a tall one. Two are as in columns, and
    /// four are two beside two, read down each side in turn.
    public static readonly LayoutSplit LargeLast = new(name: "largeLast", title: "Large Last", offeredFrom: 3, offeredTo: 3, arrangements: [
        LayoutCellArrangement.Whole, LayoutCellArrangement.LeftAndRight, LayoutCellArrangement.LargeLast, LayoutCellArrangement.TwoBesideTwo
    ]);

    /// Two side by side over a wide one. Two are as in rows, and four are as
    /// in columns.
    public static readonly LayoutSplit LargeBelow = new(name: "largeBelow", title: "Large Below", offeredFrom: 3, offeredTo: 3, arrangements: [
        LayoutCellArrangement.Whole, LayoutCellArrangement.TopAndBottom, LayoutCellArrangement.LargeBelow, LayoutCellArrangement.TwoByTwo
    ]);

    public static IReadOnlyList<LayoutSplit> All { get; } = [Columns, Rows, Line, LargeLast, LargeBelow];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the layout editor calls the split.
    [Localized]
    public string Title { get; }

    private readonly int offeredFrom;
    private readonly int offeredTo;

    /// How it arranges each number of buttons, from one to the most a piece
    /// holds.
    private readonly IReadOnlyList<LayoutCellArrangement> arrangements;

    #endregion

    #region Constructors

    private LayoutSplit(string name, string title, int offeredFrom, int offeredTo, IReadOnlyList<LayoutCellArrangement> arrangements) {
        Name = name;
        Title = title;
        this.offeredFrom = offeredFrom;
        this.offeredTo = offeredTo;
        this.arrangements = arrangements;
    }

    #endregion

    #region Actions - Lookup

    public static LayoutSplit? Named(string? name) => All.FirstOrDefault(split => split.Name == name);

    #endregion

    #region Actions - Arranging

    /// How it arranges `count` buttons.
    internal LayoutCellArrangement Arrangement(int count) => arrangements[Math.Clamp(count, 1, arrangements.Count) - 1];

    /// Every split, this one first, as what keeps a group's own goes before
    /// what changes it.
    internal IEnumerable<LayoutSplit> BeforeOthers() => All.Where(split => split != this).Prepend(this);

    /// This split where it `fits`, or else the first that does, or null.
    internal LayoutSplit? First(Func<LayoutSplit, bool> fits) => BeforeOthers().FirstOrDefault(fits);

    /// Whether a person may choose it for `count` buttons.
    internal bool IsOffered(int count) => count >= offeredFrom && count <= offeredTo;

    #endregion
}
