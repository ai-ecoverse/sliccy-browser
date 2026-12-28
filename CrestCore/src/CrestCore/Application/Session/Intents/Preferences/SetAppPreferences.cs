using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Sets the app-wide behavior preferences. The persistent workspace keeps
/// them on this device; they never sync. The translation rules keep to the
/// rule set's own limits, and the palette names each kind of result once.
public sealed record SetAppPreferences(Guid WorkspaceId, AppPreferences Preferences) : AppPreferenceIntent(WorkspaceId) {
    #region Actions - Changing

    internal override AppPreferences Changed(AppPreferences preferences) => Preferences with {
        TranslationRules = AutomaticTranslationRules.Restore(Preferences.TranslationRules).Rules,
        Palette = Preferences.Palette.Restored()
    };

    #endregion
}
