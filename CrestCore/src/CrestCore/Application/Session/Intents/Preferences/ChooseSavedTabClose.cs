namespace CrestCore.Contracts;

/// Chooses where a saved tab opens after it is closed.
public sealed record ChooseSavedTabClose(Guid WorkspaceId, SavedTabClosePolicy Policy) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) => preferences with { SavedTabClose = Policy };

    #endregion
}
