using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Moves a tab to the Space `DestinationSpaceId`: into `FolderId` or to the
/// top level of `Placement`'s section there, or of the section it is in,
/// before the tab `BeforeTabId` or after the section's last tab. A split
/// member leaves its split. The window that asked shows the tab it showed
/// before in the Space the tab left, when it showed the moved one; when this
/// device's link preferences follow moved tabs and it does not show the Space
/// manager, it moves to the destination and shows the moved tab. Saved with the
/// sync journal before the intent returns. Refused with `AlreadyInSpace` for
/// the Space the tab is in, with `TabLimitReached` or `PinnedTabsFull` when the
/// destination has no room, whatever the window's layout holds, and with
/// `UnknownFolder` or `InvalidFolderPlacement` for a folder that is not there
/// or not in the section.
public sealed record MoveTabToSpace(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId, Guid DestinationSpaceId,
    TabPlacement? Placement, Guid? FolderId, Guid? BeforeTabId) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    /// Moves the tab to another Space of this workspace. The issuing window
    /// gives up the tab it showed for the one it showed before, and when the
    /// device follows moved tabs it moves to the destination and shows it
    /// there.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        if (DestinationSpaceId == SpaceId) throw new Rejected(new AlreadyInSpace(SpaceId));
        var edit = workspace.Editing(turn.Basis, WindowId, SpaceId);
        var followUp = edit.FollowUp;
        var destination = workspace.Editable(turn.Basis, DestinationSpaceId);
        var receiving = BrowserTabCollection.Restore(destination);
        _ = edit.Edited.Tab(TabId);
        var follows = workspace.FollowsMovedTabs && followUp.Follows;
        var shownThere = followUp.Window?.Tab(destination.Id);
        var shown = edit.Edited.TransferTo(receiving, TabId, edit.Shown, edit.FallbackWithout(new HashSet<Guid> { TabId }), Placement,
            FolderId, BeforeTabId, afterSelection: false, shownThere, turn.Now);
        if (follows) {
            receiving.Tab(TabId).Activate(turn.Now);
            shownThere = TabId;
        }
        receiving.PruneSplitMetadata();
        followUp.ShowTab(SpaceId, shown).ShowTab(destination.Id, shownThere);
        if (follows) followUp.ShowSpace(destination.Id);
        return edit.Result(turn.Basis, SyncStaging.Transfer, alsoEdited: receiving.Capture(destination));
    }

    #endregion
}
