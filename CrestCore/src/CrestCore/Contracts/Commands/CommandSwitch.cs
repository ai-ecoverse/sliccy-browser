namespace CrestCore.Contracts;

/// Something of a window a command turns on or off and only the platform knows
/// the state of, such as its sidebar or the Library. The platform names each
/// that is on in a `CommandContext`, and the command that turns it says which
/// it is, so a menu checks it and a button marks it without naming either.
/// `All` keeps its order, since a switch travels as its index.
public sealed class CommandSwitch {
    #region Static Variables

    /// The sidebar stands beside the page, rather than put away or floating
    /// over it.
    public static readonly CommandSwitch Sidebar = new(name: "sidebar");

    /// The window hides every side and bar until the pointer reaches its edge.
    public static readonly CommandSwitch PageOnly = new(name: "pageOnly");

    public static readonly CommandSwitch LayoutEditor = new(name: "layoutEditor");

    /// Any of the Library's lists is open.
    public static readonly CommandSwitch Library = new(name: "library");

    public static readonly CommandSwitch History = new(name: "history");

    public static readonly CommandSwitch Archive = new(name: "archive");

    public static readonly CommandSwitch Downloads = new(name: "downloads");

    /// The person is choosing what of the page to capture.
    public static readonly CommandSwitch Capture = new(name: "capture");

    public static readonly CommandSwitch TranslationToolbar = new(name: "translationToolbar");

    public static IReadOnlyList<CommandSwitch> All { get; } = [
        Sidebar, PageOnly, LayoutEditor, Library, History, Archive, Downloads, Capture, TranslationToolbar
    ];

    #endregion

    #region Variables

    public string Name { get; }

    #endregion

    #region Constructors

    private CommandSwitch(string name) => Name = name;

    #endregion

    #region Actions - Lookup

    public static CommandSwitch? Named(string? name) => All.FirstOrDefault(known => known.Name == name);

    #endregion
}
