using CrestCore.Application;

namespace CrestCore.Contracts;

/// Reports the sizes that say how many pins the window's layout has room for,
/// as a window sends them once it settles at a size. The core holds them while
/// the window is open and never saves them, and works the room out from the
/// layout each time, so a changed layout needs no new report. From then on a
/// pin the window asks for beyond its room is refused with `PinnedTabsFull`,
/// and what the window shows says how much room is left (see
/// `WindowState.PinnedRoom`).
public sealed record ReportWindowRoom(Guid WindowId, LayoutEditFacts Facts) : WindowIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) {
        ArgumentNullException.ThrowIfNull(Facts);
        var window = device.Opened(WindowId);
        var session = device.Workspace(window.WorkspaceId).Current;
        lock (device.Gate) Device.Publish(device.Changing([window], measured => measured.Measure(Facts), session), turn.Changes);
    }

    #endregion
}
