namespace CrestCore.Contracts;

/// Chooses where among the open tabs a tab the person opens from a link goes,
/// which from then on no longer follows where new tabs open.
public sealed record ChooseLinkTabPosition(Guid WorkspaceId, NewTabPosition Position) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) => preferences with { LinkTabPosition = Position };

    #endregion
}
