using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

public sealed partial class NativeSessionAuthority {
    #region Actions - App preferences

    /// Refuses any workspace but the persistent one, with
    /// `PersistentWorkspaceRequired`: it alone keeps the app-wide behavior
    /// preferences and takes setup and imports. The preferences stay on this
    /// device: sync neither uploads nor replaces them, and no edit of them
    /// reaches the journal.
    internal void RequirePersistent() {
        if (!workspaceKind.KeepsAppPreferences) throw new Rejected(new PersistentWorkspaceRequired(workspaceId));
    }

    /// `basis` with `preferences`, keeping its record when they are equal.
    internal SessionEdit Preferred(SessionState basis, AppPreferences preferences) =>
        new(preferences == basis.AppPreferences ? basis : basis with { AppPreferences = preferences }, Staging: null);

    /// The app's preferences `basis` follows: its own, or, in a workspace
    /// that keeps none, the persistent session's.
    internal AppPreferences Preferences(SessionState basis) =>
        basis.AppPreferences ?? device?.PersistentPreferences() ?? AppPreferences.Default;

    #endregion
}
