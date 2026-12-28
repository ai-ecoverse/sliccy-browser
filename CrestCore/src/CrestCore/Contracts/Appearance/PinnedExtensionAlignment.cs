namespace CrestCore.Contracts;

/// Where pinned extensions stand in the room their piece keeps when they
/// fill fewer cells than it holds: in the middle, as a device starts, or to
/// either side. A short last row stands the same way. The device store
/// spells an alignment as its `Name`, so a name never changes, and an
/// alignment travels as its index in `All`, so `All` is append-only.
public sealed class PinnedExtensionAlignment {
    #region Static Variables

    public static readonly PinnedExtensionAlignment Leading = new(name: "leading", title: "Left", symbol: "align.horizontal.left",
        fraction: 0);

    /// The middle of the room; the alignment a device starts with.
    public static readonly PinnedExtensionAlignment Center = new(name: "center", title: "Center",
        symbol: "align.horizontal.center", fraction: 0.5);

    public static readonly PinnedExtensionAlignment Trailing = new(name: "trailing", title: "Right",
        symbol: "align.horizontal.right", fraction: 1);

    public static IReadOnlyList<PinnedExtensionAlignment> All { get; } = [Leading, Center, Trailing];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the alignment is called.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the alignment.
    public string Symbol { get; }

    /// How much of a row's spare room stands before its first extension:
    /// none, half or all of it.
    public double Fraction { get; }

    #endregion

    #region Constructors

    private PinnedExtensionAlignment(string name, string title, string symbol, double fraction) {
        Name = name;
        Title = title;
        Symbol = symbol;
        Fraction = fraction;
    }

    #endregion

    #region Actions - Lookup

    public static PinnedExtensionAlignment? Named(string? name) => All.FirstOrDefault(alignment => alignment.Name == name);

    #endregion
}
