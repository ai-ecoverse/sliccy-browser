using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Takes back the clear `ClearId` that `ClearCurrentTabs`, or a `CloseTabs`
/// that names one, made in a Space: each tab it archived that is still in the
/// archive, and each Start Page it let go, opens again where it stood, in its
/// folder and split, which come back as they were when the clear took them.
/// A saved folder and its saved tabs come back under new identities, each tab
/// published as `TabCopied`, since a deletion another device already took wins
/// over anything that keeps the old one.
/// Tabs opened since keep their places. The window that asked shows the Space,
/// unless it shows the Space manager, on the tab it showed there when it
/// cleared; after a `CloseTabs` that left that tab open, on the tab it shows
/// there now. Refused with `ClearedTabsGone` when the workspace no longer
/// remembers the clear, or none of its tabs is left to bring back.
public sealed record RestoreClearedTabs(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid ClearId) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    /// Opens the tabs the clear archived again where they stood, and the
    /// issuing window shows the tab the clear remembers for it.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        if (workspace.RememberedClear(ClearId) is not { } mark || mark.Before.Id != space.Id)
            throw new Rejected(new ClearedTabsGone(ClearId));
        var open = turn.Basis.Spaces.SelectMany(candidate => candidate.Tabs).Select(tab => tab.Id).ToHashSet();
        TabState[] returning = [.. mark.Before.Tabs.Where(tab => mark.TabIds.Contains(tab.Id) && !open.Contains(tab.Id))
            .Select(tab => Returning(tab, space)).OfType<TabState>()];
        if (returning.Length == 0) throw new Rejected(new ClearedTabsGone(ClearId));
        var ids = returning.Select(tab => tab.Id).ToHashSet();
        var remaining = space with { ArchivedTabs = [.. space.ArchivedTabs.Where(archived => !ids.Contains(archived.Tab.Id))] };
        var edited = BrowserTabCollection.Restore(remaining);
        var remade = Remade(mark, returning, turn.Ids);
        Guid Present(Guid id) => remade.TryGetValue(id, out var made) ? made : workspace.PresentIdentity(id);
        TabState Named(TabState tab) => tab with { Id = Present(tab.Id), FolderId = tab.FolderId is { } folder ? Present(folder) : null };
        var before = mark.Before with {
            Tabs = [.. mark.Before.Tabs.Select(Named)],
            Folders = [.. mark.Before.Folders.Select(folder => folder with {
                Id = Present(folder.Id),
                ParentId = folder.ParentId is { } parent ? Present(parent) : null,
                OrderAnchorTabId = folder.OrderAnchorTabId is { } anchor ? Present(anchor) : null
            })]
        };
        TabState[] reopened = [.. returning.Select(Named)];
        edited.RestoreCleared(before, reopened, mark.FolderIds.Select(Present).ToHashSet(), turn.Now);
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        if (mark.Shown is { } showed && Present(showed) is var shown && edited.Tabs.Any(tab => tab.Id == shown))
            followUp.ShowTab(space.Id, shown);
        if (followUp.Follows) followUp.ShowSpace(space.Id);
        SessionTabEvents events = new([.. returning.Where(tab => remade.ContainsKey(tab.Id))
            .Select(tab => new SessionTabCopy(tab.Id, remade[tab.Id]))], Favicon: null);
        return new(turn.Basis.Replacing(edited.Capture(remaining)), SyncStaging.Creation, followUp,
            events.Opening(WindowId, space.Id, [.. reopened.Select(tab => tab.Id)])) {
            Clears = remade.Count > 0 ? mark with { Remade = remade } : null
        };
    }

    /// The new identity of each saved folder `mark` took and each saved tab of
    /// `returning`, which a deletion took from every device.
    private static Dictionary<Guid, Guid> Remade(NativeSessionAuthority.ClearMark mark, IReadOnlyList<TabState> returning, IIdSource ids) =>
        mark.Before.Folders.Where(folder => mark.FolderIds.Contains(folder.Id) && !folder.GoesWhenEmptied).Select(folder => folder.Id)
            .Concat(returning.Where(tab => tab.Placement.IsDurable).Select(tab => tab.Id))
            .ToDictionary(id => id, _ => ids.Next());

    /// What `cleared`, as the Space held it before the clear, opens as: its
    /// latest record in `space`'s archive, back in the section, folder and
    /// split it sat in and at the address it was saved with, or itself for a
    /// Start Page, which the clear never archived. Null for a tab no longer in
    /// the archive.
    private static TabState? Returning(TabState cleared, SpaceState space) =>
        space.ArchivedTabs.LastOrDefault(archived => archived.Tab.Id == cleared.Id) is { } archived
            ? archived.Tab with {
                Placement = cleared.Placement,
                FolderId = cleared.FolderId,
                SplitGroupId = cleared.SplitGroupId,
                SavedUrl = cleared.SavedUrl,
                SavedTitle = cleared.SavedTitle,
                SavedFaviconUrl = cleared.SavedFaviconUrl,
                SavedIconAccent = cleared.SavedIconAccent
            }
            : cleared.IsStartPage ? cleared : null;

    #endregion
}
