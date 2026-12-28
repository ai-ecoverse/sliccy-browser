using CrestCore.Application;

namespace CrestCore.Contracts;

/// Closes `TabId` of `SpaceId`, the tab window `WindowId` highlights among its
/// `RecentTabs` while it holds them for `HeldSpaceId`, the way `CloseTab`
/// closes one. It ends with a `CloseReady` that says whether the tab closed,
/// once its page answered. A list whose Space the window no longer shows, or
/// may no longer show, closes nothing, before the page is asked and after.
/// The Start Page `CloseTab` keeps, since only the window would be left to
/// close, leaves the window showing no tab when it `IsLastHeld`, the only item
/// the list still holds, and stays otherwise.
public sealed record CloseRecentTab(Guid RequestId, Guid WindowId, Guid HeldSpaceId, Guid SpaceId, Guid TabId, bool IsLastHeld)
    : CloseIntent(RequestId) {
    #region Actions - Closing

    internal override void Apply(ClosePreparations preparations, CoreTurn turn) {
        var app = turn.App;
        var window = app.Device.Opened(WindowId);
        if (!Recent(app, window).Any(item => item.SpaceId == SpaceId && item.FocusedTabId == TabId)) {
            Answer(closed: false, turn);
            return;
        }
        var close = new CloseTab(window.WorkspaceId, WindowId, SpaceId, TabId);
        if (IsLastHeld && Device.Refusal(app.Device.Workspace(window.WorkspaceId), close, turn.Now, app.Pages) is LastStartPage) {
            if (app.Device.Showing(WindowId, SpaceId)?.TabId == TabId) turn.Commit(new ShowTab(WindowId, SpaceId, TabId: null));
            Answer(closed: true, turn);
            return;
        }
        preparations.DismissTabs(close, WindowId, turn, (answering, dismissal, _) => {
            var closes = Recent(app, window).Count > 0;
            if (closes) close.CommitDismissed(dismissal, WindowId, answering);
            Answer(closes, answering);
        }, kept: answering => Answer(closed: false, answering));
    }

    /// What the window switches between while it still shows the held Space,
    /// which a locked one lists nothing of.
    private IReadOnlyList<RecentTabItem> Recent(CrestApp app, Window window) =>
        app.Device.Showing(WindowId, spaceId: null)?.SpaceId == HeldSpaceId
        && Device.Available(app.Device.Workspace(window.WorkspaceId).Current, HeldSpaceId) is { } space
            ? app.Device.RecentItems(window, space, app.Pages)
            : [];

    private void Answer(bool closed, CoreTurn turn) => turn.Changes.Publish(new CloseReady(RequestId, closed));

    #endregion
}
