using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Opens a tab, `TabId`, showing `Content` in `Placement`'s section of a
/// Space. `Opening` says where among the open tabs it goes: where the app's
/// preferences put such a tab, at the top, at the bottom or after the tab
/// `AfterTabId` names, or, when they leave it there, directly after that tab,
/// always outside its split. An opening that follows the shown tab goes by the
/// one the window that asked shows, or would show, in the Space when
/// `AfterTabId` names none; any other goes where its section puts a new tab.
/// While the preferences put it after its source, one opened behind goes after
/// those opened behind the same tab that the window has not shown yet. While
/// they place it and open new tabs in their folder, it joins the folder the
/// tab `AfterTabId` names sits in, a saved one only as its opening says: at
/// the folder's end, or after that tab in the same way. When `Shows`, the
/// window that asked shows the tab and its Space; otherwise the tab opens
/// behind the one that window shows, which a close returns to once it has
/// walked the tabs opened behind it, and the window's recent tabs list it
/// when the person or their page opened it. Refused with `TabLimitReached` or
/// `PinnedTabsFull` when the Space, the section or the window's room for pins
/// is full, and with `UnsupportedAddress` for an address a page cannot load.
public sealed record OpenTab(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId, TabContent Content, TabPlacement Placement,
    Guid? AfterTabId, bool Shows, TabOpening Opening) : SessionIntent(WorkspaceId) {
    #region Variables

    /// Whether the person or a page they use opened the tab, rather than an
    /// agent or an extension, so that opening it behind counts as using it: as
    /// `Opening` says, unless a page asked for it (see `PageOffered`).
    internal bool OpenedForPerson { get; init; } = Opening.IsPersons;

    #endregion

    #region Actions - Session

    /// Opens the tab, which the issuing window shows when the intent asks.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        if (turn.Basis.Spaces.Any(candidate => candidate.Tabs.Any(tab => tab.Id == TabId)))
            throw new Rejected(new TabAlreadyExists(TabId));
        var edited = BrowserTabCollection.Restore(space);
        int pinned = edited.PinnedCount;
        var tab = BrowserTab.Restore(workspace.NewTab(TabId, Content, Placement, turn.Now));
        // The preferences place open tabs only.
        var opening = Placement.IsDurable ? TabOpening.Beside : Opening;
        var position = opening.Position(workspace.Preferences(turn.Basis));
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        var after = position is { PlacesAfterCurrent: false } ? null
            : AfterTabId ?? (opening.FollowsShownTab ? followUp.Window?.Entering(space) : null);
        var behind = position is null || Shows || after is not { } source ? null
            : followUp.UnvisitedAfter(space.Id, edited.SplitWith(source));
        edited.InsertTab(tab, position is not null ? position.InsertionIndex(edited, after, behind)
            : after is { } origin ? edited.InsertionIndexAfter(origin) : null);
        workspace.RequirePinRoom(WindowId, pinned, edited);
        // Only a tab the intent names lends its folder: the shown tab an
        // unnamed one falls back to says where the new tab goes, not that it
        // belongs with it.
        if (position is not null && AfterTabId is { } from && workspace.NewTabsJoinFolder(turn.Basis))
            edited.JoinFolderOf(from, tab.Id, turn.Now, opening.SavesInSavedFolder, position.PlacesAfterCurrent, behind);
        if (Shows) followUp.ShowTab(space.Id, tab.Id).ShowSpace(space.Id);
        else followUp.OpenBehind(space.Id, tab.Id, after, OpenedForPerson);
        return new(turn.Basis.Replacing(edited.Capture(space)), SyncStaging.Creation, followUp,
            SessionTabEvents.None.Opening(WindowId, space.Id, tab.Id));
    }

    #endregion
}
