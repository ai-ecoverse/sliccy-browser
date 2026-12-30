using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

public sealed partial class NativeSessionAuthority {
    #region Static Variables

    /// What a folder created without a title is called.
    internal const string NewFolderTitle = "New Folder";

    /// The name a new folder takes: `title`, which the app sends in its own
    /// language, or "New Folder" when it sends none.
    internal static string FolderTitle(string? title) => string.IsNullOrWhiteSpace(title) ? NewFolderTitle : title;

    #endregion

    #region Actions - Splits

    /// Joins `tabId` to the split of `targetId` in `edited`, the organization
    /// of `space`, and shows the joined tab in the issuing window. A copy
    /// starts from where its source's page is now; see `StartFromSourcePage`.
    /// A durable target's split copied into new tabs keeps its name, icon and
    /// tint; `inPlace` forms it in a saved target's section instead.
    internal SessionEdit Joining(SessionState basis, SpaceState space, BrowserTabCollection edited, Guid windowId, Guid tabId, Guid targetId,
        int? index, Pages? pages, DateTimeOffset now, IIdSource ids, bool inPlace = false) {
        var target = edited.Tab(targetId);
        var durableGroup = target.Placement.IsDurable ? target.SplitGroupId : null;
        var joined = edited.JoinSplit(tabId, targetId, index, ids, now, inPlace);
        foreach (var (source, copyId) in joined.Copies) StartFromSourcePage(edited.Tab(copyId), source, windowId, pages);
        if (durableGroup is { } copied && joined.Copies.Any(pair => pair.Source == targetId)
            && edited.Tab(joined.SelectedTab).SplitGroupId is { } copy)
            edited.CopySplitMetadata(copied, copy, now);
        edited.PruneSplitMetadata();
        var followUp = new WindowFollowUp(IssuingWindow(windowId));
        if (followUp.Follows) followUp.ShowTab(space.Id, joined.SelectedTab).ShowSpace(space.Id);
        return new(basis.Replacing(edited.Capture(space)), SyncStaging.Edit, followUp,
            new([.. joined.Copies.Select(pair => new SessionTabCopy(pair.Source, pair.Copy))], null));
    }

    /// `space`'s organization after `edit`, with the Space's other records kept.
    internal SessionEdit Organizing(SessionState basis, Guid spaceId, SyncStaging staging, Action<BrowserTabCollection> edit) {
        var space = Editable(basis, spaceId);
        var edited = BrowserTabCollection.Restore(space);
        edit(edited);
        return new(basis.Replacing(edited.Capture(space)), staging);
    }

    #endregion

    #region Actions - Pins

    /// Refuses with `PinnedTabsFull` an edit asked for in `windowId` that left
    /// `edited` with more pinned tabs than the `held` it had before, when the
    /// window's layout has no room for them. An edit that names no window
    /// keeps only the limit every Space has.
    internal void RequirePinRoom(Guid? windowId, int held, BrowserTabCollection edited) {
        int more = edited.PinnedCount - held;
        if (more <= 0 || device?.RoomForPins(workspaceId, windowId, held) is not { } room || room.Holds(more)) return;
        throw new Rejected(new PinnedTabsFull(room.Capacity, InLayout: true));
    }

    #endregion

    #region Actions - Split identity

    /// A split's name, icon, tint, collapses or opening, which only a split of two or
    /// more tabs has. `choose` sets what `choice` names, which is dated `now`. A choice
    /// that is already the split's changes nothing.
    internal SessionEdit Identifying(SessionState basis, Guid spaceId, Guid groupId, DateTimeOffset now, SplitChoice choice,
        Func<SplitGroupState, SplitGroupState> choose) {
        var space = Editable(basis, spaceId);
        var run = space.Tabs.SkipWhile(tab => tab.SplitGroupId != groupId).TakeWhile(tab => tab.SplitGroupId == groupId);
        if (run.Take(SplitGroupState.MinimumMembers).Count() < SplitGroupState.MinimumMembers) throw new Rejected(new UnknownSplitGroup(groupId));
        var existing = space.SplitGroups.FirstOrDefault(group => group.Id == groupId);
        var current = existing ?? new SplitGroupState(groupId);
        var chosen = choose(current);
        if (chosen == current) return new(basis, SyncStaging.Edit);
        var edited = choice.Dated(chosen, BrowserEditTimestamp.Normalize(now));
        IReadOnlyList<SplitGroupState> groups = existing is null ? [.. space.SplitGroups, edited]
            : [.. space.SplitGroups.Select(candidate => candidate.Id == groupId ? edited : candidate)];
        return new(basis.Replacing(space with { SplitGroups = groups }), SyncStaging.Edit);
    }

    #endregion
}
