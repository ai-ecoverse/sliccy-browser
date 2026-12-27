namespace CrestCore.Contracts;

/// Chooses when a space after a search provider's shortcut in the palette
/// searches that provider.
public sealed record ChooseProviderSpaceTrigger(Guid WorkspaceId, SearchProviderSpaceTrigger Trigger) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) =>
        preferences with { Palette = preferences.Palette with { ProviderSpaceTrigger = Trigger } };

    #endregion
}
