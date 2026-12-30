using CrestCore.Application;

namespace CrestCore.Contracts;

/// The workspace and window a desktop read model may have missed when an
/// intent's reply was lost. Reading them together preserves the order of
/// the sidebar tabs and the cards the window shows.
public sealed record WindowCatchUp(Guid WorkspaceId, Guid WindowId) : Query<CaughtUp> {
    #region Actions - Answering

    internal override CaughtUp Answer(CrestApp app) {
        var window = app.Device.Opened(WindowId);
        if (window.WorkspaceId != WorkspaceId) throw new Rejected(new WindowNotOpen(WindowId));
        var opened = app.Device.Workspace(WorkspaceId).Opened();
        lock (app.Device.Gate) return new([
            opened,
            new WindowChanged(app.Device.PublishedWindows[WindowId]),
        ]);
    }

    #endregion
}
