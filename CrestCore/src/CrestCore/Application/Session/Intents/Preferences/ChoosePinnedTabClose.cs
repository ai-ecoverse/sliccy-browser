namespace CrestCore.Contracts;

/// Chooses where a pinned tab opens after it is closed.
public sealed record ChoosePinnedTabClose(Guid WorkspaceId, SavedTabClosePolicy Policy) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) => preferences with { PinnedTabClose = Policy };

    #endregion
}
