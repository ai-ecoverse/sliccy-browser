namespace CrestCore.Contracts;

/// An end of the address in the bar, which holds one piece or none. An end
/// travels as its index in `All`, so `All` is append-only.
public sealed class BarAddressEnd {
    #region Static Variables

    /// Where the site's name starts.
    public static readonly BarAddressEnd Lead = new(name: "lead", held: layout => layout.Lead,
        holding: (layout, piece) => layout with { Lead = piece });

    /// Where the site's name ends.
    public static readonly BarAddressEnd Trail = new(name: "trail", held: layout => layout.Trail,
        holding: (layout, piece) => layout with { Trail = piece });

    public static IReadOnlyList<BarAddressEnd> All { get; } = [Lead, Trail];

    #endregion

    #region Variables

    public string Name { get; }

    private readonly Func<BarLayout, BarPiece?> held;
    private readonly Func<BarLayout, BarPiece, BarLayout> holding;

    #endregion

    #region Constructors

    private BarAddressEnd(string name, Func<BarLayout, BarPiece?> held, Func<BarLayout, BarPiece, BarLayout> holding) {
        Name = name;
        this.held = held;
        this.holding = holding;
    }

    #endregion

    #region Actions - Placing

    /// The piece this end of `layout` holds, or null for none.
    internal BarPiece? Held(BarLayout layout) => held(layout);

    /// `layout` with `piece` at this end, in place of what it held.
    internal BarLayout Holding(BarLayout layout, BarPiece piece) => holding(layout, piece);

    #endregion
}
