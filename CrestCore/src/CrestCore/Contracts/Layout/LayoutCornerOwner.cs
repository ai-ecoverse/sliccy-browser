namespace CrestCore.Contracts;

/// What a corner of the window belongs to: its side, which runs through it to
/// the window's edge, its bar, which runs across it, or itself, a small
/// section of its own as tall as the bar and as wide as the side. Nothing
/// else stands in a corner, so what holds it never overlaps. The device store
/// spells an owner as its `Name`, and an owner travels as its index in `All`,
/// so `All` is append-only.
public sealed class LayoutCornerOwner {
    #region Static Variables

    /// The side runs through the corner, as every corner starts.
    public static readonly LayoutCornerOwner Side = new(name: "side", title: "Sidebar", symbol: "sidebar.left",
        takesFromSide: false, holdsPieces: false);

    /// The bar runs across the corner to the window's edge.
    public static readonly LayoutCornerOwner Bar = new(name: "bar", title: "Bar", symbol: "rectangle.topthird.inset.filled",
        takesFromSide: true, holdsPieces: false);

    /// The corner is a section of its own, which holds pieces in a row.
    public static readonly LayoutCornerOwner Own = new(name: "own", title: "Own Corner", symbol: "rectangle.inset.topleft.filled",
        takesFromSide: true, holdsPieces: true);

    public static IReadOnlyList<LayoutCornerOwner> All { get; } = [Side, Bar, Own];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the owner is called in the editor.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the owner.
    public string Symbol { get; }

    /// Whether the side stops short of the corner, which its bar or the
    /// corner itself then holds.
    public bool TakesFromSide { get; }

    /// Whether the corner holds pieces of its own.
    public bool HoldsPieces { get; }

    #endregion

    #region Constructors

    private LayoutCornerOwner(string name, string title, string symbol, bool takesFromSide, bool holdsPieces) {
        Name = name;
        Title = title;
        Symbol = symbol;
        TakesFromSide = takesFromSide;
        HoldsPieces = holdsPieces;
    }

    #endregion

    #region Actions - Lookup

    public static LayoutCornerOwner? Named(string? name) => All.FirstOrDefault(owner => owner.Name == name);

    #endregion
}
