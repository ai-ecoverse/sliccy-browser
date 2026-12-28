using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Moves the tabs and folders a person selected in a window to the Space
/// `DestinationSpaceId`, which the window presents beside theirs, as the
/// Space manager does, and files them there into `FolderId` or the top level
/// of `Placement`'s section, before the tab `BeforeTabId` or the folder
/// `BeforeFolderId`, or at the list's end, in the order the sidebar lists
/// them. A folder moves with everything inside it, its folders under
/// identities the core gives them there, and a picked tab moves alone,
/// leaving its split. The window gives up a moved tab it showed for the one
/// it showed before and stays where it is, whatever this device's link
/// preferences say. Refused with `AlreadyInSpace` for the Space they are in,
/// `SelectionChanged` for a Space the window does not present,
/// `TabAlreadyExists` when the destination holds one of the tabs, open or in
/// its archive, `CannotMoveSplitAcrossSpaces` for a split member picked with
/// anything else, `PinnedTabsFull` when the window's layout has no room for
/// the pins it would add there, and the rules of moving tabs and folders to
/// another Space and of filing them there.
public sealed record FileTabsInSpace(Guid WorkspaceId, Guid WindowId, Guid SpaceId, TabSelection Selection, Guid DestinationSpaceId,
    TabPlacement Placement, Guid? FolderId, Guid? BeforeTabId, Guid? BeforeFolderId) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    /// Moves the selection into the destination's list in one edit of both
    /// Spaces; the window keeps the Space it shows.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        ArgumentNullException.ThrowIfNull(Placement);
        var batch = workspace.Selecting(turn.Basis, WindowId, SpaceId, Selection);
        if (DestinationSpaceId == SpaceId) throw new Rejected(new AlreadyInSpace(SpaceId));
        if (batch.FollowUp.Window?.Presents(turn.Basis, DestinationSpaceId) != true) throw new Rejected(new SelectionChanged());
        var destination = workspace.Editable(turn.Basis, DestinationSpaceId);
        // The edit sees only what it archives itself; the destination's own
        // archive is checked here, as a folder's move to another Space checks it.
        if (destination.ArchivedTabs.FirstOrDefault(archived => batch.Selected.Holds(archived.Tab.Id)) is { } held)
            throw new Rejected(new TabAlreadyExists(held.Tab.Id));
        var receiving = BrowserTabCollection.Restore(destination);
        int pinned = receiving.PinnedCount;
        var shown = batch.Edited.FileSelectedInto(receiving, batch.Selected, Placement, FolderId, BeforeTabId, BeforeFolderId,
            batch.Shown, batch.Fallback(), turn.Ids, turn.Now);
        workspace.RequirePinRoom(WindowId, pinned, receiving);
        receiving.PruneSplitMetadata();
        batch.FollowUp.ShowTab(batch.Space.Id, shown);
        return batch.Result(turn.Basis, batch.Selected.HoldsFolders ? SyncStaging.FolderMove : SyncStaging.Transfer,
            alsoEdited: receiving.Capture(destination));
    }

    #endregion
}
