using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether a window shows the rows of a Space's saved tabs: unfolded, or in a
/// layout that stands the open tabs without the title that folds them. The
/// Space manager's cards keep their titles in every layout, so while it is up
/// the fold alone says. False for a Space the window can't show.
public sealed record ShowsSavedTabs(Guid WindowId, Guid SpaceId) : Query<bool> {
    #region Actions - Answering

    internal override bool Answer(CrestApp app) {
        var window = app.Device.Opened(WindowId);
        if (Device.Available(app.Device.Workspace(window.WorkspaceId).Current, SpaceId) is not { } space) return false;
        bool showsCards;
        lock (app.Device.Gate) showsCards = window.ShowsSpaceManager;
        return (showsCards ? space : app.Device.Drawn(space)).Shows(TabPlacement.Saved);
    }

    #endregion
}
