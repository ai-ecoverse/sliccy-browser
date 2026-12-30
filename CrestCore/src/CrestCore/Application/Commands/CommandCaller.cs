using CrestCore.Contracts;

namespace CrestCore.Application;

/// Who asked for what a command turn runs: a command named outright, as a key
/// or a button names one, a row chosen from a menu, or an agent the person
/// approved.
/// `Entry`: The row the person chose, or null for a command named outright.
/// `IsAgent`: Whether an agent asked, so what it did or didn't do is told to
/// the agent, and what the person looks at stays.
internal sealed record CommandCaller(ChooseMenuEntry? Entry, bool IsAgent = false) {
    #region Static Variables

    /// A command named outright.
    internal static readonly CommandCaller Direct = new(Entry: null);

    /// A command an agent named.
    internal static readonly CommandCaller Agent = new(Entry: null, IsAgent: true);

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

    /// The window that does what a turn at `place` leaves to the platform: the
    /// one that hears the turn, but for an agent's, which may work with none
    /// open and then asks the application.
    internal Guid? WindowAsked(CommandPlace place) => IsAgent ? place.Window?.Id : WindowAt(place);

    #endregion
}
