using CrestCore.Contracts;

namespace CrestCore.Application;

/// Who asked for what a command turn runs: a command named outright, as a key
/// or a button names one, or a row chosen from a menu.
/// `Entry`: The row the person chose, or null for a command named outright.
internal sealed record CommandCaller(ChooseMenuEntry? Entry) {
    #region Static Variables

    /// A command named outright.
    internal static readonly CommandCaller Direct = new(Entry: null);

    #endregion

    #region Variables

    /// Whether the person chose a menu's row.
    internal bool ChoseRow => Entry is not null;

    /// What the surface that showed the menu can do now, when it said.
    internal SidebarMenuSurface? Surface => Entry?.Surface;

    #endregion

    #region Actions - Reading

    /// The window that hears what a turn at `place` asks of the platform. A
    /// command is for the window its context names, though the core may not
    /// know it, as closing a window it never opened is. A row is for its
    /// window only while that is open, and for the application after that.
    internal Guid? WindowAt(CommandPlace place) => ChoseRow ? place.Window?.Id : place.Context.WindowId;

    #endregion
}
