using CrestCore.Application;

namespace CrestCore.Contracts;

/// Lays every Space a window can show out as cards over its pages, as the
/// Space manager does, or takes them away. While they show, the window
/// presents every one of those Spaces, so a drop may land in any of them, and
/// it keeps the Space and the tab it shows until it is asked to show a tab,
/// which takes them away. Asking for what the window already does publishes
/// nothing.
public sealed record PresentSpaceManager(Guid WindowId, bool Shows) : WindowIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) {
        var window = device.Opened(WindowId);
        if (window.ShowsSpaceManager == Shows) return;
        var session = device.Workspace(window.WorkspaceId).Current;
        lock (device.Gate) {
            Device.Publish(device.Changing([window], shown => shown.PresentSpaceManager(Shows), session), turn.Changes);
        }
    }

    #endregion
}
