using CrestCore.Application;

namespace CrestCore.Contracts;

/// Puts the tab `TabId` and the tabs a person selected in a window into the new
/// folder `FolderId` of that tab's section, saved or open, in its place,
/// named `Title`, which the app sends in its own language, in the default
/// folder color, holding that tab first. Refused with
/// `InvalidFolderPlacement` when `TabId` is not a saved or open tab at the top
/// level, or is in a split or the selection, or is a Start Page. With
/// `IsGroup` it makes a group, which only the open tabs hold.
public sealed record FolderTabsAround(
    Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid FolderId, TabSelection Selection, Guid TabId, string? Title = null,
    bool IsGroup = false)
    : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var batch = workspace.Selecting(turn.Basis, WindowId, SpaceId, Selection);
        batch.Edited.FolderSelectedAround(batch.Selected, FolderId, TabId, NativeSessionAuthority.FolderTitle(Title),
            FolderState.DefaultColor, turn.Now, IsGroup);
        return batch.Result(turn.Basis, SyncStaging.Batch);
    }

    #endregion
}
