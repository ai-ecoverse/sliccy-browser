namespace CrestCore.Contracts;

/// How a command stands in the window's chrome as a button: how the button
/// draws, and in which order a row that runs out of room folds it into its
/// More menu, lower first and zero last of all. Beside a side on the window's
/// right it draws `TrailingSymbol`, which points at that side, where it has
/// one. One that `KeepsWindowCorner` stays in the window's corner as the
/// sidebar that leads with it comes and goes, and one that `OpensLibrary`
/// says which side the Library's own sidebar slides in from. In an address
/// field, one that `ShowsWithSite` shows only while the field shows a site and
/// isn't being edited, and one that `GivesWayWhenNarrow` leaves the field to
/// the address where it is too narrow to keep both, until the pointer is over
/// the field.
public sealed record CommandButton(CommandButtonView View, int FoldPriority = 2, string? TrailingSymbol = null,
    bool KeepsWindowCorner = false, bool OpensLibrary = false, bool ShowsWithSite = false, bool GivesWayWhenNarrow = false) {
    #region Static Variables

    /// The button of a command that says nothing of its own.
    internal static CommandButton Plain { get; } = new(CommandButtonView.Plain);

    #endregion
}
