namespace CrestCore.Contracts;

/// What becomes of an item carried away from the strip it was lifted from. It
/// travels as its index in `All`, so `All` is append-only.
public sealed class StripExit {
    #region Static Variables

    /// The item keeps a place in the strip wherever it goes: the one it last
    /// had, or the nearest.
    public static readonly StripExit HoldsLast = new(name: "holdsLast");

    /// The item has no place away from the strip, and one lifted from it and
    /// let go there leaves it.
    public static readonly StripExit TakesOut = new(name: "takesOut");

    public static IReadOnlyList<StripExit> All { get; } = [HoldsLast, TakesOut];

    #endregion

    #region Variables

    public string Name { get; }

    #endregion

    #region Constructors

    private StripExit(string name) => Name = name;

    #endregion
}
