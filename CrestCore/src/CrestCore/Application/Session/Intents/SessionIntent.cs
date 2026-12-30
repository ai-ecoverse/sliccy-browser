using CrestCore.Application;

namespace CrestCore.Contracts;

/// An intent about the browsing data one workspace's session holds: its
/// Spaces' history, archive, tabs, folders and splits. The core stamps the
/// edit with its own clock, and the session publishes what the edit changed.
/// An intent that changes nothing publishes nothing.
public abstract record SessionIntent(Guid WorkspaceId) : TurnIntent {
    #region Variables

    /// Whether the session the edit leaves is checked whole rather than
    /// against the one it edits, as an import that brings Spaces whole is.
    internal virtual bool ValidatesWholeSession => false;

    /// What the intent asks of its window once a dismissal actually commits,
    /// in order.
    internal IReadOnlyList<PlatformAction> AfterDismissal { get; init; } = [];

    #endregion

    #region Abstract Methods

    /// The edit the intent makes to the session the turn reads, or null for
    /// one that has nothing to do, such as a sweep the last one covers. The
    /// workspace holds its gate, and validates the edit before it commits it.
    internal abstract SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn);

    /// The tabs the intent lets go of in `workspace` as it stands now, or null
    /// for one that dismisses none. One that does commits by
    /// `CommitDismissing`.
    internal virtual TabDismissal? Dismissal(NativeSessionAuthority workspace) => null;

    #endregion

    #region Actions - Session

    /// Moves what the intent names out of this workspace into another, when
    /// it does, and answers whether it did; without `commits` it only checks
    /// the move. Only a tab moving to a window of another workspace does.
    internal virtual bool MovedAcross(NativeSessionAuthority workspace, DateTimeOffset now, bool commits) => false;

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) => Commit(turn.App, turn.Changes);

    /// Commits the intent to the session of the workspace it names. An intent
    /// that asks more of the device first or afterwards adds to it.
    internal virtual void Commit(CrestApp app, ChangeFeed changes) => CommitToWorkspace(app);

    /// Commits the intent's `Dismissal` for window `windowId` once every page
    /// it takes agrees to go, which is at once where none is asked. The commit,
    /// the word that the pages may go and then each of `AfterDismissal`, or
    /// `afterDismissal` for an intent that names none, reach the platform in
    /// one batch.
    internal void CommitDismissing(CrestApp app, ChangeFeed changes, Guid windowId, PlatformAction? afterDismissal = null) =>
        app.ClosePreparations.DismissTabs(this, windowId, new CoreTurn(app, changes), (answering, dismissal, hearingWindowId) => {
            CommitDismissed(dismissal, windowId, answering);
            IReadOnlyList<PlatformAction> followUps = AfterDismissal.Count == 0 && afterDismissal is not null
                ? [afterDismissal] : AfterDismissal;
            foreach (var action in followUps) answering.Changes.Publish(new PlatformActionRequested(hearingWindowId, action));
        });

    /// Commits `dismissal`, whose pages agreed to go, lets go of them, and
    /// brings back a page that stopped while hidden and shows in their place.
    internal void CommitDismissed(TabDismissal dismissal, Guid windowId, CoreTurn turn) {
        var agreed = turn.App.Pages.Affected(WorkspaceId, windowId, dismissal).ToList();
        CommitToWorkspace(turn.App);
        turn.App.Pages.LetGo(WorkspaceId, dismissal, agreed, turn);
        turn.App.Pages.RecoverShown(turn);
    }

    private void CommitToWorkspace(CrestApp app) =>
        app.Device.Workspace(WorkspaceId).Handle(this, app.Clock.Now, app.Ids, app.Pages);

    #endregion
}
