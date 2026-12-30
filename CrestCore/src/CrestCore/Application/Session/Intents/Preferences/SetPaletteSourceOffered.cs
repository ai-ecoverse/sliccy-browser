namespace CrestCore.Contracts;

/// Sets whether the command palette offers results of `Source`, leaving
/// every other kind as it is.
public sealed record SetPaletteSourceOffered(Guid WorkspaceId, PaletteSource Source, bool IsOffered) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) =>
        preferences with { Palette = preferences.Palette.Offering(Source, IsOffered) };

    #endregion
}
