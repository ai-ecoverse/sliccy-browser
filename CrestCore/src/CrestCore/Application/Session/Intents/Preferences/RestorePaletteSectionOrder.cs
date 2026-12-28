namespace CrestCore.Contracts;

/// Puts the palette's sections back in their default order, each kept on or
/// off and showing as many rows as the person set.
public sealed record RestorePaletteSectionOrder(Guid WorkspaceId) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) =>
        preferences with { Palette = preferences.Palette.RestoringSectionOrder() };

    #endregion
}
