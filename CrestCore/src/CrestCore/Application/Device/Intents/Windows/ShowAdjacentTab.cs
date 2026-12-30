using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows the tab one stop from the one a window shows, in the order its Space's
/// sidebar shows them (see `SidebarStops`), wrapping at both ends. The tabs a
/// closed folder keeps under its row are stops too (see `Window.StepStops`). A
/// split is one stop, and stepping onto it shows its first tab. A shown tab the
/// sidebar hides in a collapsed folder or section steps from where it lives
/// there, and a shown Start Page from the ends. Shows the tab as `RevealTab`
/// does. Publishes nothing when the window shows no tab, the Space
/// shows no stops, or the step leads back to the stop it shows.
public sealed record ShowAdjacentTab(Guid WindowId, AdjacentDirection Direction) : WindowIntent {
    #region Actions - Device

    /// Steps the window's tab through its Space's sidebar, showing the tab the
    /// step reaches the way `RevealTab` does.
    internal override void Apply(Device device, CoreTurn turn) {
        var window = device.Opened(WindowId);
        var session = device.Workspace(window.WorkspaceId).Current;
        var loaded = turn.Pages.LoadedTabs(window.WorkspaceId, WindowId);
        Guid spaceId;
        lock (device.Gate) spaceId = window.ShownSpaceId;
        if (Device.Available(session, spaceId) is not { } space) return;
        var drawn = device.Drawn(space);
        Guid? next;
        lock (device.Gate) next = window.Tab(spaceId) is { } shown ? window.StepStops(drawn, loaded).Step(shown, Direction) : null;
        if (next is { } reached) new RevealTab(WindowId, space.Id, reached).Apply(device, turn);
    }

    #endregion
}
