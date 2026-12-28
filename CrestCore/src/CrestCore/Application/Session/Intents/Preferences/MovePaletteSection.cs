namespace CrestCore.Contracts;

/// Moves the palette's section `Source` to stand at `Index` among the
/// sections a person arranges, held to their range.
public sealed record MovePaletteSection(Guid WorkspaceId, PaletteSource Source, int Index) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) =>
        preferences with { Palette = preferences.Palette.MovingSection(Source, Index) };

    #endregion
}
