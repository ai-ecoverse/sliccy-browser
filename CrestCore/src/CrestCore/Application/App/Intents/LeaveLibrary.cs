using CrestCore.Application;

namespace CrestCore.Contracts;

/// The app's process is about to end, with every edit saved: the copy of the
/// library an older version opens lets go of what the person removed, and
/// takes this device's windows and choices, before the intent returns. A
/// platform whose process ends without closing the core sends it last. It
/// publishes nothing.
public sealed record LeaveLibrary : Intent {
    #region Actions - Routing

    internal override IReadOnlyList<Change> Route(CrestApp app) {
        app.Storage?.LeaveOlderCopy();
        return [];
    }

    #endregion
}
