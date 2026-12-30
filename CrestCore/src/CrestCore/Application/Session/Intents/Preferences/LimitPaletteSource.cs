namespace CrestCore.Contracts;

/// Sets the most rows the palette shows of `Source`; a number outside one to
/// `PalettePreferences.MaximumLimit` goes back to the kind's own.
public sealed record LimitPaletteSource(Guid WorkspaceId, PaletteSource Source, int Limit) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) =>
        preferences with { Palette = preferences.Palette.Limiting(Source, Limit).Restored() };

    #endregion
}
