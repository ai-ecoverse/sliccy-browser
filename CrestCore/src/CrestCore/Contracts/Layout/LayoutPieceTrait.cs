namespace CrestCore.Contracts;

/// Something true of a kind of piece wherever it stands, which the layout
/// editor lists under the piece's settings so a person knows how it behaves:
/// that each Space has its own, that it takes no room while empty, that every
/// layout keeps one, or that a layout may hold many. Each trait says itself
/// which kinds it describes. A trait travels as its index in `All`, so `All`
/// is append-only.
public sealed class LayoutPieceTrait {
    #region Static Variables

    /// The piece shows the shown Space's own, which slide in with the Space.
    public static readonly LayoutPieceTrait PerSpace = new(name: "perSpace",
        title: "Each Space has its own, which slide in when you switch.", symbol: "square.3.layers.3d",
        describes: kind => kind.IsPerSpace);

    /// The piece takes no room while it has nothing to show; the editor still
    /// draws where it goes.
    public static readonly LayoutPieceTrait HidesWhenEmpty = new(name: "hidesWhenEmpty",
        title: "Takes no room while it has nothing to show. The editor still shows where it goes.", symbol: "eye.slash",
        describes: kind => kind.HidesWhenEmpty);

    /// Every layout keeps the piece, so the editor can't remove it.
    public static readonly LayoutPieceTrait Required = new(name: "required",
        title: "Every layout keeps one, so it can’t be removed.", symbol: "lock", describes: kind => kind.IsRequired);

    /// A layout may hold the piece as many times as a person likes.
    public static readonly LayoutPieceTrait Many = new(name: "many", title: "A layout can hold as many as you like.",
        symbol: "plus.square.on.square", describes: kind => kind.AllowsMany);

    public static IReadOnlyList<LayoutPieceTrait> All { get; } = [PerSpace, HidesWhenEmpty, Required, Many];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the trait says of a piece, as a sentence.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands beside what it says.
    public string Symbol { get; }

    private readonly Func<LayoutPieceKind, bool> describes;

    #endregion

    #region Constructors

    private LayoutPieceTrait(string name, string title, string symbol, Func<LayoutPieceKind, bool> describes) {
        Name = name;
        Title = title;
        Symbol = symbol;
        this.describes = describes;
    }

    #endregion

    #region Actions - Describing

    /// Whether the trait is true of every piece of `kind`.
    public bool Describes(LayoutPieceKind kind) => describes(kind);

    #endregion
}
