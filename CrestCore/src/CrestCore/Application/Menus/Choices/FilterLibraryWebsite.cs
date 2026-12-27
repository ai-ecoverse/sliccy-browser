using CrestCore.Application;

namespace CrestCore.Contracts;

/// Narrows the current Library section to a page's exact host, or excludes it.
public sealed record FilterLibraryWebsite(Guid WorkspaceId, Guid SpaceId, UtilitySurface Surface, string Host, bool Excluded) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (MenuSpace.Unlocked(turn.App, WorkspaceId, turn.WindowId, SpaceId) is null) return;
        turn.Request(new ChooseUtilityFilter(Surface, UtilityFilter.Everything,
            new LibraryChip(LibraryField.Website, null, Host, Excluded, null, null), SpaceId));
    }

    #endregion
}
