namespace CrestCore.Contracts;

/// Which shortcuts the shortcut settings list: a command by how its keys
/// stand now, and the keys the platform keeps for itself. `All` is
/// append-only, and its order is the order a choice lists them in.
public sealed class ShortcutFilter {
    #region Static Variables

    public static readonly ShortcutFilter Everything = new(name: "everything", title: "All", emptyTitle: "No Shortcuts",
        shows: _ => true, showsFixed: true);
    public static readonly ShortcutFilter Changed = new(name: "changed", title: "Changed", emptyTitle: "No Changed Shortcuts",
        shows: binding => binding.IsCustomized, showsFixed: false);
    public static readonly ShortcutFilter WithoutKeys = new(name: "withoutKeys", title: "No Keys", emptyTitle: "Every Action Has Keys",
        shows: binding => binding.Keys is null, showsFixed: false);
    public static readonly ShortcutFilter SetBySystem = new(name: "setBySystem", title: "Set by the System",
        emptyTitle: "No Shortcuts Set by the System", shows: _ => false, showsFixed: true);

    public static IReadOnlyList<ShortcutFilter> All { get; } = [Everything, Changed, WithoutKeys, SetBySystem];

    #endregion

    #region Variables

    public string Name { get; }

    [Localized]
    public string Title { get; }

    /// What the list says while the filter leaves it empty.
    [Localized]
    public string EmptyTitle { get; }

    private readonly Func<ShortcutBinding, bool> shows;
    private readonly bool showsFixed;

    #endregion

    #region Constructors

    private ShortcutFilter(string name, string title, string emptyTitle, Func<ShortcutBinding, bool> shows, bool showsFixed) {
        Name = name;
        Title = title;
        EmptyTitle = emptyTitle;
        this.shows = shows;
        this.showsFixed = showsFixed;
    }

    #endregion

    #region Actions - Lookup

    public static ShortcutFilter? Named(string? name) => All.FirstOrDefault(filter => filter.Name == name);

    #endregion

    #region Actions - Filtering

    /// Those of `bindings` the filter lists.
    internal IReadOnlyList<ShortcutBinding> Listing(IReadOnlyList<ShortcutBinding> bindings) => [.. bindings.Where(shows)];

    /// `kept`, the keys the platform keeps, where the filter lists them.
    internal IReadOnlyList<FixedShortcutBinding> Listing(IReadOnlyList<FixedShortcutBinding> kept) => showsFixed ? kept : [];

    #endregion
}
