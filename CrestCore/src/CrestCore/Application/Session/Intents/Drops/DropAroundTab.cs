using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Drops the lift on the saved or open tab `TabId`, putting that tab and then
/// the lift into a new folder of its section in its place, named `Title`,
/// which the app sends in its own language, in the default folder color: a
/// lift dropped on a saved tab is saved with it. One tab goes in as
/// `CreateFolder` puts it, leaving its split; any other lift as
/// `FolderTabsAround` does. Refused with `InvalidFolderPlacement` when `TabId`
/// is not a saved or open tab at the top level, or is in a split or the lift,
/// or is a Start Page.
public sealed record DropAroundTab(
    Guid WorkspaceId, Guid WindowId, Guid SpaceId, TabSelection Selection, Guid TabId, string? Title = null)
    : SidebarDrop(WorkspaceId, WindowId, SpaceId, Selection) {
    #region Actions - Session

    internal override SessionIntent Committed(NativeSessionAuthority.Lift lift, IIdSource ids) {
        if (lift.Alone is not { } tab)
            return new FolderTabsAround(WorkspaceId, WindowId, SpaceId, ids.Next(), Selection, TabId, Title);
        var target = lift.Work.Edited.Tab(TabId);
        return FoldsAround(target, tab.Id)
            ? new CreateFolder(WorkspaceId, SpaceId, ids.Next(), target.Placement, ParentId: null, Title,
                FolderState.DefaultColor, FolderState.DefaultSymbol, [TabId, tab.Id], LeavesSplits: true) { InPlaceOf = TabId }
            : throw new Rejected(new InvalidFolderPlacement());
    }

    /// Whether a new folder may be made around `target` for `tabId`: it is a
    /// tab at the top level of a section that holds folders, saved or open,
    /// in no split, not a Start Page, and not the tab itself.
    private static bool FoldsAround(BrowserTab target, Guid tabId) =>
        target.Id != tabId && target.Placement.HoldsFolders && target.FolderId is null && target.SplitGroupId is null
        && !target.Content.IsStartPage;

    #endregion
}
