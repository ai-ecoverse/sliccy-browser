namespace CrestCore.Contracts;

/// The edge of the screen the bar stands on. The device store spells an edge
/// as its `Name`, so a name never changes, and an edge travels as its index
/// in `All`, so `All` is append-only.
public sealed class BarEdge {
    #region Static Variables

    /// The bottom of the screen, where the bar starts.
    public static readonly BarEdge Bottom = new(name: "bottom");
    public static readonly BarEdge Top = new(name: "top");

    public static IReadOnlyList<BarEdge> All { get; } = [Bottom, Top];

    #endregion

    #region Variables

    public string Name { get; }

    #endregion

    #region Constructors

    private BarEdge(string name) => Name = name;

    #endregion

    #region Actions - Lookup

    public static BarEdge? Named(string? name) => All.FirstOrDefault(edge => edge.Name == name);

    #endregion
}
