using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows the second of the window's recent tabs (see `RecentTabs`), the one
/// it showed or opened behind last before the one on screen, as `RevealTab`
/// does. Among tabs opened behind one page that goes from the
/// latest to the first, then back to that page.
/// A split is one item and shows the page used last. Publishes nothing when
/// there is no other item to show.
public sealed record ShowMostRecentTab(Guid WindowId) : WindowIntent {
    #region Actions - Device

    /// Shows the second recent item's focused tab the way `RevealTab` does.
    internal override void Apply(Device device, CoreTurn turn) {
        var window = device.Opened(WindowId);
        var session = device.Workspace(window.WorkspaceId).Current;
        Guid spaceId;
        lock (device.Gate) spaceId = window.ShownSpaceId;
        var items = Device.Available(session, spaceId) is { } space ? device.RecentItems(window, space, turn.Pages) : [];
        if (items.Count > 1) new RevealTab(WindowId, items[1].SpaceId, items[1].FocusedTabId).Apply(device, turn);
    }

    #endregion
}
