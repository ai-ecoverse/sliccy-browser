namespace CrestCore.Contracts;

/// Chooses whether the command palette keeps its rows under a header for
/// their kind or blends them into one ranked list.
public sealed record ChoosePaletteLayout(Guid WorkspaceId, PaletteLayout Layout) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) =>
        preferences with { Palette = preferences.Palette with { Layout = Layout } };

    #endregion
}
