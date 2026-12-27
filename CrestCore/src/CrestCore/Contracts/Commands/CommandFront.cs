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

    /// A Quick Window, which shows its page and has no tabs of its own.
    public static readonly CommandFront QuickWindow = new(name: "quickWindow",
        allows: command => command.ActsOnPage || command.RunsWithoutWindow, obstacle: new UnavailableInQuickWindow(),
        closing: new CloseHostWindow());

    /// Every front, from the one nearest the person to the one farthest.
    public static IReadOnlyList<CommandFront> All { get; } = [LayoutEditor, Palette, LibrarySearch, Peek, SidebarSelection, QuickWindow];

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

    #endregion

    #region Constructors

    private CommandFront(string name, Func<BrowserCommand, bool>? allows = null, Rejection? obstacle = null,
        PlatformAction? closing = null) {
        Name = name;
        this.allows = allows ?? (_ => true);
        this.obstacle = obstacle;
        Closing = closing;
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
