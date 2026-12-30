using CrestCore.Application;

namespace CrestCore.Contracts;

/// The window that takes a page kept from a Quick Window in `SpaceId`, over
/// this device's windows as the platform stacks them, frontmost first
/// (`WindowIds`): the frontmost over the persistent session already showing the
/// Space; else the window the Quick Window opened from (`FromWindowId`), while
/// it is open; else the frontmost. With none open, it is the window that
/// `WindowToReopen` would open.
public sealed record WindowForKeptPage(Guid SpaceId, Guid FromWindowId, IReadOnlyList<Guid> WindowIds) : Query<ReopenedWindow> {
    #region Actions - Answering

    internal override ReopenedWindow Answer(CrestApp app) {
        if (app.Device.FrontWindowShowing(SpaceId, WindowIds) is { } showing) return new(showing, OpensWindow: false);
        if (app.Device.OpenWindow(FromWindowId) is not null) return new(FromWindowId, OpensWindow: false);
        return new WindowToReopen(WindowIds).Answer(app);
    }

    #endregion
}
