using CrestCore.Application;

namespace CrestCore.Contracts;

/// Narrows the current Library section to a page's exact host, or excludes it.
public sealed record FilterLibraryWebsite(Guid WorkspaceId, Guid SpaceId, UtilitySurface Surface, string Host, bool Excluded) : MenuChoice {
    #region Actions - Rows

    /// The rows of a page or a download from `host` in the section `surface`,
    /// or none when it came from no website.
    internal static IReadOnlyList<MenuRow> Rows(MenuSpace scope, UtilitySurface surface, string? host) => host is null ? [] : [
        Row(scope, surface, host, MenuLabel.OnlyWebsite, "globe", excluded: false),
        Row(scope, surface, host, MenuLabel.ExcludeWebsite, "minus.circle", excluded: true)
    ];

    private static MenuActionRow Row(MenuSpace scope, UtilitySurface surface, string host, MenuLabel label, string symbol, bool excluded) =>
        new(new MenuNamedTitle(label, host), new SymbolMenuIcon(symbol),
            new FilterLibraryWebsite(scope.WorkspaceId, scope.Space.Id, surface, host, excluded));

    #endregion

    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (MenuSpace.Unlocked(turn.App, WorkspaceId, turn.WindowId, SpaceId) is null) return;
        turn.Request(new ChooseUtilityFilter(Surface, UtilityFilter.Everything,
            new LibraryChip(LibraryField.Website, null, Host, Excluded, null, null), SpaceId));
    }

    #endregion
}
