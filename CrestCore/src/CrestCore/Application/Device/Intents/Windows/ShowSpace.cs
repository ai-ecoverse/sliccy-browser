using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows a Space in a window, on the tab the window last showed there while
/// it still exists, or else on the Space's fallback tab. A Space that is gone
/// or being deleted publishes nothing.
public sealed record ShowSpace(Guid WindowId, Guid SpaceId) : WindowIntent {
    #region Actions - Device

    internal override void Apply(Device device, DeviceTurn turn) {
        var window = device.Opened(WindowId);
        var workspace = device.Workspace(window.WorkspaceId);
        var session = workspace.Current;
        if (Device.Available(session, SpaceId) is not { } space || window.ShownSpaceId == space.Id) return;
        // A locked Space opens no Start Page, so its tab stays free to load once it's unlocked.
        var ready = device.Platform.Tabs.ManagesTabPageResidency && !workspace.IsLocked(space)
            ? space.ShownWithoutLoading(turn.Pages.LoadedTabs(window.WorkspaceId))
            : null;
        lock (device.Gate) Device.Publish(device.Changing([window], shown => shown.ShowSpace(space, ready), session), turn.Changes);
    }

    #endregion
}
