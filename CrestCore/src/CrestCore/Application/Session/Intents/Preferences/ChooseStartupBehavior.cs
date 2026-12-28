namespace CrestCore.Contracts;

/// Chooses what a new window shows first.
public sealed record ChooseStartupBehavior(Guid WorkspaceId, StartupBehavior Behavior) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) => preferences with { Startup = Behavior };

    #endregion
}
