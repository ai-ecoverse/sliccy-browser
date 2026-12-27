namespace CrestCore.Contracts;

/// Turns one on-or-off choice of the app's behavior preferences on or off,
/// leaving every other as it is. The persistent workspace keeps them on this
/// device; they never sync.
public sealed record SetAppPreferenceSwitch(Guid WorkspaceId, AppPreferenceSwitch Choice, bool IsOn) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) => Choice.Setting(preferences, IsOn);

    #endregion
}
