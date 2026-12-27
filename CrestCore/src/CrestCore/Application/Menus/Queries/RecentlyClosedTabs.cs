using CrestCore.Application;

namespace CrestCore.Contracts;

/// The tabs a Space archived last, newest first, as holding New Tab lists
/// them: the first is the one `ReopenClosedTab` reopens, and
/// `RestoreArchivedTab` reopens any of them. It answers the tabs rather than a
/// menu, since a row wears its site's own icon, which the platform draws. A view
/// of Crest's own, such as Settings, is listed once however often it was closed.
/// A Space that is gone, locked or being deleted answers none.
public sealed record RecentlyClosedTabs(Guid WorkspaceId, Guid SpaceId) : Query<IReadOnlyList<ArchivedTabState>> {
    #region Static Variables

    /// The most tabs the list holds.
    private const int ListedLimit = 5;

    #endregion

    #region Actions - Answering

    internal override IReadOnlyList<ArchivedTabState> Answer(CrestApp app) =>
        MenuSpace.Unlocked(app, WorkspaceId, windowId: null, SpaceId) is { } scope
            ? [.. scope.Space.RecentlyClosed.DistinctBy(Listed).Take(ListedLimit)]
            : [];

    /// What tells one row of the list from another: the view of Crest's own a
    /// tab showed, or the tab itself.
    private static (NativeTabContent? View, Guid Tab) Listed(ArchivedTabState closed) =>
        closed.Tab.NativeContent is { } view ? (view, Guid.Empty) : (null, closed.Tab.Id);

    #endregion
}
