namespace CrestCore.Contracts;

/// Something that stands in front of a window's tab and takes part in its
/// commands: which of them still run behind it, and what Close closes while it
/// is there. Only the platform knows what stands, so it names each in a
/// `CommandContext`; the order they stand in is `All`'s, front to back, here
/// for every platform. `All` keeps its order, since a front travels as its
/// index.
public sealed class CommandFront {
    #region Static Variables

    /// The layout editor covers the window, so only the command that opened it
    /// runs.
    public static readonly CommandFront LayoutEditor = new(name: "layoutEditor",
        allows: command => command == BrowserCommand.CustomizeLayout, obstacle: new LayoutBeingEdited());

    /// The command palette, unless the command was picked in it: a pick puts
    /// the palette away first, so Close Tab picked there closes the tab.
    public static readonly CommandFront Palette = new(name: "palette", closing: new DismissPalette());

    /// The Library's list with its search field, which Find goes to.
    public static readonly CommandFront LibrarySearch = new(name: "librarySearch");

    /// A Peek over the tab.
    public static readonly CommandFront Peek = new(name: "peek", closing: new ClosePeek());

    /// The sidebar's selection while it has the keyboard and holds more than
    /// the shown tab.
    public static readonly CommandFront SidebarSelection = new(name: "sidebarSelection", closing: new CloseSidebarSelection());

    /// The tabs of a narrow window, which cover its page until one is picked.
    public static readonly CommandFront TabViewer = new(name: "tabViewer");

    /// A Quick Window, which shows its page and has no tabs of its own.
    public static readonly CommandFront QuickWindow = new(name: "quickWindow",
        allows: command => command.ActsOnPage || command.WithoutWindow is not null, obstacle: new UnavailableInQuickWindow(),
        closing: new CloseHostWindow(), isWindow: true);

    /// An extension's popup over a window, which keeps its keys but for the
    /// one that goes on to the next extension's popup and those that need no
    /// window at all, such as New Window.
    public static readonly CommandFront ExtensionPopup = new(name: "extensionPopup",
        allows: command => command == BrowserCommand.OpenNextExtension || command.WithoutWindow?.Includes([]) == true, obstacle: new UnavailableInExtensionPopup());

    /// A window of the application that browses nothing, such as setup.
    public static readonly CommandFront AppWindow = new(name: "appWindow",
        allows: command => command.WithoutWindow is not null, obstacle: new NoWindowOpen(), closing: new CloseHostWindow(), isWindow: true);

    /// Every front, from the one nearest the person to the one farthest.
    public static IReadOnlyList<CommandFront> All { get; } = [LayoutEditor, Palette, LibrarySearch, Peek, SidebarSelection, TabViewer, QuickWindow, ExtensionPopup, AppWindow];

    #endregion

    #region Variables

    public string Name { get; }

    private readonly Func<BrowserCommand, bool> allows;

    /// Why a command it doesn't let run can't, or null for one that lets every
    /// command run.
    private readonly Rejection? obstacle;

    /// What Close asks of the platform while it stands in front, or null when
    /// Close goes on to what is behind it.
    internal PlatformAction? Closing { get; }

    /// Whether it is a window of its own, which closes, rather than something
    /// over a browser window.
    internal bool IsWindow { get; }

    #endregion

    #region Constructors

    private CommandFront(string name, Func<BrowserCommand, bool>? allows = null, Rejection? obstacle = null,
        PlatformAction? closing = null, bool isWindow = false) {
        Name = name;
        this.allows = allows ?? (_ => true);
        this.obstacle = obstacle;
        Closing = closing;
        IsWindow = isWindow;
    }

    #endregion

    #region Actions - Lookup

    public static CommandFront? Named(string? name) => All.FirstOrDefault(front => front.Name == name);

    #endregion

    #region Actions - Commands

    /// Why `command` can't run while this stands in front, or null when it can.
    internal Rejection? Obstacle(BrowserCommand command) => allows(command) ? null : obstacle;

    #endregion
}
