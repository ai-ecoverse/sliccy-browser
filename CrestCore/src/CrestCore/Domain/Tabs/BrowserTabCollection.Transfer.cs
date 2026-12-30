using CrestCore.Contracts;

namespace CrestCore.Domain;

public sealed partial class BrowserTabCollection {
    #region Actions - Transfer

    /// Moves ownership without closing, archiving, or creating a replacement tab.
    /// All destination checks precede mutation of either collection. Refused with
    /// `TabAlreadyExists` when the destination holds the tab or keeps it in its
    /// archive, `TabLimitReached` or `PinnedTabsFull` when it has no room,
    /// `UnknownFolder` for a folder the destination does not hold, and
    /// `InvalidFolderPlacement` for one outside the section or a tab named to
    /// go before itself.
    public Guid? TransferTo(BrowserTabCollection destination, Guid id, Guid? selected, Guid? fallback,
        TabPlacement? requestedPlacement, Guid? requestedFolder, Guid? before,
        bool afterSelection, Guid? destinationSelection, DateTimeOffset now) {
        ArgumentNullException.ThrowIfNull(destination);
        if (ReferenceEquals(this, destination)) throw new ArgumentException("A tab moves to another Space.", nameof(destination));
        var tab = Tab(id);
        if (destination.tabs.Any(t => t.Id == id) || destination.archive.Any(archived => archived.Tab.Id == id))
            throw new Rejected(new TabAlreadyExists(id));
        if (destination.tabs.Count >= MaximumTabs) throw new Rejected(new TabLimitReached(MaximumTabs));
        var placement = requestedPlacement ?? tab.Placement;
        // A folder the move names must be there, in the section it moves to.
        if (requestedFolder is { } named && (destination.KnownFolder(named).Location != placement || !placement.HoldsFolders))
            throw new Rejected(new InvalidFolderPlacement());
        Guid? folder = requestedFolder;
        RequireRoom(placement, destination.tabs.Count(t => t.Placement == placement) + 1);
        if (before == id) throw new Rejected(new InvalidFolderPlacement());
        bool Matches(BrowserTab tab) => tab.Placement == placement && tab.FolderId == folder;
        int insertion = before is { } anchor ? destination.tabs.FindIndex(t => t.Id == anchor && Matches(t)) : -1;
        HashSet<Guid> foldersBefore = [];
        if (insertion < 0 && folder is { } empty
            && StandingPlace(new FolderTree(destination.folders), empty, destination.tabs) is var (standing, earlier))
            (insertion, foldersBefore) = (standing, earlier);
        if (insertion < 0) {
            int last = destination.tabs.FindLastIndex(Matches);
            insertion = last >= 0 ? last + 1 : NextSection(destination.tabs, placement);
        }
        if (afterSelection && destination.tabs.FindIndex(t => t.Id == destinationSelection) is var origin && origin >= 0) {
            insertion = origin + 1;
            foldersBefore = [];
            if (destination.tabs[origin].SplitGroupId is { } group)
                while (insertion < destination.tabs.Count && destination.tabs[insertion].SplitGroupId == group) insertion++;
        }
        var ordered = new FolderTree(folders).PreserveOrder([id], tabs);
        tabs.Remove(tab); folders.Clear(); folders.AddRange(ordered);
        tab.Place(placement, folder, now); tab.SetSplit(null); tab.MarkPosition(now);
        destination.tabs.Insert(insertion, tab);
        var standingFolders = Standing(destination.folders, foldersBefore, id);
        destination.folders.Clear(); destination.folders.AddRange(standingFolders);
        // Cross-Space organization retains a singleton's stored membership,
        // as checkpoint repair does for incomplete sync batches. A window
        // transfer explicitly detaches and normalizes its source run.
        if (afterSelection) NormalizeSplits(now); else RepairSplitMembership();
        destination.RepairSplitMembership();
        return selected == id ? fallback is { } next && tabs.Any(t => t.Id == next) ? next : null : selected;
    }

    /// Moves the open tab `id` back to `home`, the place it left when a move
    /// took it to another workspace: into its folder there, or to the end of
    /// its section once that folder is gone, before the nearest row that
    /// followed it and is still there, or last. A pinned tab whose section
    /// filled up meanwhile goes where that section overflows to.
    internal void ReturnTo(TabHome home, Guid id, DateTimeOffset now) {
        var placement = home.Tab.Placement.Fitting(tabs.Count(tab => tab.Placement == home.Tab.Placement) + 1);
        var folder = folders.FirstOrDefault(kept => kept.Id == home.Tab.FolderId && kept.Location == placement)?.Id;
        SidebarRow? next = null;
        if (placement == home.Tab.Placement && folder == home.Tab.FolderId) {
            var rows = SidebarOutline.Of(TabStates, folders).Lists.First(list => list.Section == placement && list.FolderId == folder).Rows;
            next = home.Following.Select(following => rows.FirstOrDefault(row => row.Listed.Contains(following))).FirstOrDefault(row => row is not null);
        }
        Tab(id).Belong(home);
        var before = next is { Kind.OpensList: false } ? next.Members[0] : (Guid?)null;
        if (placement.HoldsFolders)
            FileTabs([id], placement, folder, now, before, next is { Kind.OpensList: true } ? next.Id : null, detachSplitMembers: true);
        else MoveTab(id, placement, folder, before, detachSplit: true, now);
    }

    /// Moves the folder `id`, with every folder and tab inside it however
    /// deep, into `destination`, another Space's organization, at the top
    /// level of its section there, after what that section holds. Each folder
    /// is made anew there under an identity from `ids`, keeping its title,
    /// look, disclosure and place in the tree; each tab keeps its identity, its
    /// state and its split, whose name, icon, tint and collapse go with it,
    /// under an identity from `ids` for a split whose own the destination
    /// already uses.
    /// Answers the tab the window shows here next, `fallback` in place of
    /// `shown` when it moved, the tabs that moved, in order, and the folder's
    /// identity there. All
    /// destination checks precede mutation of either collection. Refused with
    /// `UnknownFolder` for a folder this Space does not hold,
    /// `TabAlreadyExists` when the destination holds one of its tabs, open or
    /// in its archive, and
    /// `TabLimitReached`, `PinnedTabsFull` or `FolderLimitReached` when the
    /// destination has no room.
    public (Guid? Shown, IReadOnlyList<Guid> Moved, Guid Folder) TransferFolderTo(BrowserTabCollection destination, Guid id, Guid? shown,
        Guid? fallback, IIdSource ids, DateTimeOffset now) {
        ArgumentNullException.ThrowIfNull(destination);
        ArgumentNullException.ThrowIfNull(ids);
        if (ReferenceEquals(this, destination)) throw new ArgumentException("A folder moves to another Space.", nameof(destination));
        var tree = new FolderTree(folders);
        var placement = KnownFolder(id).Location;
        var moving = tree.Subtree(id);
        var moved = TabsInFolder(id);
        var movedIds = moved.ToHashSet();
        var held = destination.tabs.Select(tab => tab.Id)
            .Concat(destination.archive.Select(archived => archived.Tab.Id)).ToHashSet();
        foreach (var tabId in moved)
            if (held.Contains(tabId)) throw new Rejected(new TabAlreadyExists(tabId));
        if (destination.tabs.Count + moved.Count > MaximumTabs) throw new Rejected(new TabLimitReached(MaximumTabs));
        RequireRoom(placement, destination.tabs.Count(tab => tab.Placement == placement) + moved.Count);
        if (destination.folders.Count + moving.Count > FolderTree.MaximumCount)
            throw new Rejected(new FolderLimitReached(FolderTree.MaximumCount));
        // The folders keep their tree under new identities: the top one at the
        // top level, after the section's rows, and an empty one inside it
        // before the moved tab it anchors to, or else last.
        FolderState[] subtree = [.. tree.DisplayOrder().Where(folder => moving.Contains(folder.Id))];
        var copies = subtree.ToDictionary(folder => folder.Id, _ => ids.Next());
        FolderState[] made = [.. subtree.Select(folder => folder with {
            Id = copies[folder.Id],
            ParentId = folder.ParentId is { } parent && copies.TryGetValue(parent, out var copy) ? copy : null,
            OrderAnchorTabId = folder.Id != id && folder.OrderAnchorTabId is { } anchor && movedIds.Contains(anchor) ? anchor : null
        })];
        BrowserTab[] members = [.. tabs.Where(tab => movedIds.Contains(tab.Id))];
        var remaining = tree.PreserveOrder(movedIds, tabs, moving);
        remaining.RemoveAll(folder => moving.Contains(folder.Id));
        var splits = members.Select(tab => tab.SplitGroupId).OfType<Guid>().ToHashSet();
        var taken = destination.tabs.Select(tab => tab.SplitGroupId).OfType<Guid>()
            .Concat(destination.splitGroups.Select(group => group.Id)).ToHashSet();
        var renamed = splits.Where(taken.Contains).ToDictionary(group => group, _ => ids.Next());
        HandSplitMetadataTo(destination, splits, renamed);
        tabs.RemoveAll(tab => movedIds.Contains(tab.Id));
        folders.Clear(); folders.AddRange(remaining);
        foreach (var tab in members) {
            tab.Place(placement, copies[tab.FolderId!.Value], now, preservesSplit: true);
            if (tab.SplitGroupId is { } group && renamed.TryGetValue(group, out var fresh)) tab.SetSplit(fresh);
        }
        destination.tabs.InsertRange(NextSection(destination.tabs, placement), members);
        destination.folders.AddRange(made);
        RepairSplitMembership();
        destination.RepairSplitMembership();
        return (shown is { } active && movedIds.Contains(active)
            ? fallback is { } next && tabs.Any(tab => tab.Id == next) ? next : null
            : shown, moved, copies[id]);
    }

    /// Moves `selection`, resolved here, into `destination`, another Space's
    /// organization, and files it there into `folder` or the top level of
    /// `placement`'s section, before the tab `before` or the folder
    /// `beforeFolder`, or at the list's end, in the order this Space's sidebar
    /// lists it, which the destination keeps however its sections first take
    /// the moved rows: a picked folder moves whole as `TransferFolderTo` moves
    /// it, and a picked tab alone, leaving its split. Answers the tab the window shows
    /// here next, `fallback` in place of `shown` when it moved. Refused with
    /// `CannotMoveSplitAcrossSpaces` for a split member picked with anything
    /// else, and as `TransferTo`, `TransferFolderTo` and `FileSelected` refuse.
    public Guid? FileSelectedInto(BrowserTabCollection destination, ResolvedSelection selection, TabPlacement placement,
        Guid? folder, Guid? before, Guid? beforeFolder, Guid? shown, Guid? fallback, IIdSource ids, DateTimeOffset now) {
        ArgumentNullException.ThrowIfNull(destination);
        ArgumentNullException.ThrowIfNull(selection);
        ArgumentNullException.ThrowIfNull(placement);
        if (selection.Roots.Count > 1
            && selection.Roots.FirstOrDefault(root => !root.IsFolder && Tab(root.Id).SplitGroupId is not null) is { } member)
            throw new Rejected(new CannotMoveSplitAcrossSpaces(member.Id));
        List<Guid> tabIds = [], folderIds = [], memberIds = [], order = [];
        foreach (var root in selection.Roots) {
            if (root.IsFolder) {
                (shown, var moved, var made) = TransferFolderTo(destination, root.Id, shown, fallback, ids, now);
                folderIds.Add(made);
                memberIds.AddRange(moved);
                order.Add(made);
            } else {
                shown = TransferTo(destination, root.Id, shown, fallback, placement, null, null, afterSelection: false, null, now);
                tabIds.Add(root.Id);
                memberIds.Add(root.Id);
                order.Add(root.Id);
            }
        }
        // A moved folder first lands in its own section and a moved tab in
        // `placement`'s, so the destination's sidebar order is not the picks'.
        destination.FileSelected(destination.Select(new TabSelection(tabIds, folderIds, memberIds), order), placement, folder,
            before, beforeFolder, leavesSplits: true, now);
        return shown;
    }

    #endregion
}
