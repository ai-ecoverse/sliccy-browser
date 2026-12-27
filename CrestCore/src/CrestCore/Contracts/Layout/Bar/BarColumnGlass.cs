namespace CrestCore.Contracts;

/// Whose glass a button put in the column shares: that of the buttons above
/// and below it, or its own. It travels as its index in `All`, so `All` is
/// append-only.
public sealed class BarColumnGlass {
    #region Static Variables

    /// Between two buttons that share theirs.
    public static readonly BarColumnGlass Both = new(name: "both", joinsAbove: true, joinsBelow: true);
    public static readonly BarColumnGlass Above = new(name: "above", joinsAbove: true, joinsBelow: false);
    public static readonly BarColumnGlass Below = new(name: "below", joinsAbove: false, joinsBelow: true);
    public static readonly BarColumnGlass Own = new(name: "own", joinsAbove: false, joinsBelow: false);

    public static IReadOnlyList<BarColumnGlass> All { get; } = [Both, Above, Below, Own];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether it shares the glass of the button above it.
    public bool JoinsAbove { get; }

    /// Whether the button below it shares its glass.
    public bool JoinsBelow { get; }

    #endregion

    #region Constructors

    private BarColumnGlass(string name, bool joinsAbove, bool joinsBelow) {
        Name = name;
        JoinsAbove = joinsAbove;
        JoinsBelow = joinsBelow;
    }

    #endregion
}
