using CrestCore.Application;

namespace CrestCore.Contracts;

/// An edit of the app-wide behavior preferences, which the persistent
/// workspace keeps on this device and never syncs. Refused with
/// `PersistentWorkspaceRequired` for any other workspace.
public abstract record AppPreferenceIntent(Guid WorkspaceId) : SessionIntent(WorkspaceId) {
    #region Abstract Methods

    /// The preferences the intent leaves in place of `preferences`.
    internal abstract AppPreferences Changed(AppPreferences preferences);

    #endregion

    #region Actions - Session

    internal sealed override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        workspace.RequirePersistent();
        return workspace.Preferred(turn.Basis, Changed(workspace.Preferences(turn.Basis)));
    }

    #endregion
}
