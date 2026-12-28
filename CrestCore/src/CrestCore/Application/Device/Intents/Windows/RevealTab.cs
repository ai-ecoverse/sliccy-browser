using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows a tab as `ShowTab` does, for a person who chose it away from its row:
/// by stepping to it, by its number, among the recent tabs or in the palette.
/// Once the window comes to show it, the window is asked to bring its row into
/// view (see `RevealSidebarTab`). One it already shows leaves the sidebar where
/// the person scrolled it.
public sealed record RevealTab(Guid WindowId, Guid SpaceId, Guid TabId) : WindowIntent {
    #region Actions - Device

    /// Shows the tab, and asks for its row when the window showed another.
    internal override void Apply(Device device, CoreTurn turn) {
        var window = device.Opened(WindowId);
        bool wasShown = Shows(device, window);
        new ShowTab(WindowId, SpaceId, TabId).Apply(device, turn);
        if (!wasShown && Shows(device, window))
            turn.Changes.Publish(new PlatformActionRequested(WindowId, new RevealSidebarTab(SpaceId, TabId)));
    }

    private bool Shows(Device device, Window window) {
        lock (device.Gate) return window.ShownSpaceId == SpaceId && window.Tab(SpaceId) == TabId;
    }

    #endregion
}
