using System.Text;

using CrestCore.Contracts;

namespace CrestCore.Domain;

public sealed partial class BrowserTabCollection {
    #region Static Variables

    private const int MaximumFolderSymbolBytes = 128;

    #endregion

    #region Actions - Organization

    /// Adds a folder, or a group when `isGroup`: a group sits at the top level
    /// of the open tabs, and no folder goes inside one. `madeByTidy` marks a
    /// group Tidy makes.
    public void AddFolder(Guid id, string name, TabPlacement? location = null, Guid? parent = null, bool isGroup = false,
        bool madeByTidy = false) {
        var tree = new FolderTree(folders);
        if (folders.Count >= FolderTree.MaximumCount) throw new Rejected(new FolderLimitReached(FolderTree.MaximumCount));
        if (folders.Any(f => f.Id == id)) throw new Rejected(new FolderAlreadyExists(id));
        location ??= TabPlacement.Saved;
        if (!location.HoldsFolders || isGroup && !FolderTree.PlacesGroup(location, parent))
            throw new Rejected(new InvalidFolderPlacement());
        int insertion = folders.Count;
        if (parent is { } p) {
            if (KnownFolder(p).IsGroup) throw new Rejected(new GroupHoldsOnlyTabs(p));
            location = KnownFolder(p).Location;
            if (tree.Depth(p) + 1 >= FolderTree.MaximumDepth) throw new Rejected(new FolderDepthLimitReached(FolderTree.MaximumDepth));
            var subtree = tree.Subtree(p); insertion = folders.FindLastIndex(f => subtree.Contains(f.Id)) + 1;
        }
        folders.Insert(insertion, new(id, location, FolderName(name), ParentId: parent, IsGroup: isGroup, MadeByTidy: isGroup && madeByTidy));
    }

    /// Whether the folder turned into a group, or back into a folder. Only a
    /// folder of open tabs at the top level that holds tabs and no folders
    /// becomes a group; refused with `CannotBecomeGroup` for any other.
    public bool SetFolderGroup(Guid id, bool isGroup) {
        var folder = KnownFolder(id);
        if (folder.IsGroup == isGroup) return false;
        if (isGroup && (!FolderTree.PlacesGroup(folder.Location, folder.ParentId)
            || folders.Any(f => f.ParentId == id) || !tabs.Any(t => t.FolderId == id)))
            throw new Rejected(new CannotBecomeGroup(id));
        folders[folders.IndexOf(folder)] = folder with { IsGroup = isGroup };
        return true;
    }

    public void RenameFolder(Guid id, string name) {
        var folder = KnownFolder(id);
        folders[folders.IndexOf(folder)] = folder with { Title = FolderName(name) };
    }

    public void CollapseFolder(Guid id, bool collapsed, DateTimeOffset now) {
        var folder = KnownFolder(id);
        if (folder.IsCollapsed == collapsed) return;
        folders[folders.IndexOf(folder)] = folder with { IsCollapsed = collapsed, CollapseModifiedAt = now };
    }

    /// Collapses every open folder, however deep, as collapsing each one
    /// would. Groups keep their own state.
    public void CollapseAllFolders(DateTimeOffset now) {
        for (int index = 0; index < folders.Count; index++)
            if (folders[index].CollapsesWithAll)
                folders[index] = folders[index] with { IsCollapsed = true, CollapseModifiedAt = now };
    }

    /// Whether the folder's color changed.
    public bool SetFolderColor(Guid id, BrandColor color) {
        var folder = KnownFolder(id);
        if (folder.Color == color) return false;
        folders[folders.IndexOf(folder)] = folder with { Color = color };
        return true;
    }

    /// Whether the folder's symbol changed. A symbol is an SF Symbol name or an
    /// emoji spelling, and never empty or longer than 128 UTF-8 bytes.
    public bool SetFolderSymbol(Guid id, string symbol) {
        var folder = KnownFolder(id);
        if (symbol.Length == 0 || Encoding.UTF8.GetByteCount(symbol) > MaximumFolderSymbolBytes)
            throw new Rejected(new InvalidFolderSymbol(MaximumFolderSymbolBytes));
        if (folder.Symbol == symbol) return false;
        folders[folders.IndexOf(folder)] = folder with { Symbol = symbol };
        return true;
    }

    public void DeleteFolder(Guid id, DateTimeOffset now) {
        var folder = KnownFolder(id);
        var next = folders.Where(f => f.Id != id).Select(f => f.ParentId == id ? f with { ParentId = folder.ParentId } : f).ToArray();
        var ordered = new FolderTree(next).DisplayOrder();
        foreach (var tab in tabs.Where(t => t.FolderId == id))
            tab.Place(tab.Placement, folder.ParentId, now, preservesSplit: true);
        folders.Clear(); folders.AddRange(ordered);
    }

    /// Deletes the folder `id` with every folder inside it, and each tab they
    /// hold, split members included, into the archive as open tabs. Answers
    /// the tab the window shows next: `fallback` in place of `shown` when it
    /// went, or none, and `shown` itself otherwise. Refused with
    /// `UnknownFolder` for a folder the Space does not hold.
    public Guid? DeleteFolderAndContents(Guid id, Guid? shown, Guid? fallback, DateTimeOffset now) {
        var subtree = new FolderTree(folders).Subtree(id);
        var deleting = TabsInFolder(id);
        // Only a window that showed one of the folder's tabs moves; one on
        // another tab, or on no tab at all, stays where it is.
        var deletesShown = shown is { } active && deleting.Contains(active);
        var next = DeleteIntoArchive(deleting, shown, fallback, now, ensureSelection: deletesShown);
        folders.RemoveAll(folder => subtree.Contains(folder.Id));
        return deletesShown ? next : shown;
    }

    private static void ValidateInsertion(IReadOnlyList<BrowserTab> remaining, int insertion) {
        if (insertion > 0 && insertion < remaining.Count && remaining[insertion].SplitGroupId is { } split
            && remaining[insertion - 1].SplitGroupId == split) throw new Rejected(new SplitBoundary());
    }

    private static int SectionEnd(List<BrowserTab> remaining, TabPlacement location) {
        int last = remaining.FindLastIndex(t => t.Placement == location);
        return last >= 0 ? last + 1 : NextSection(remaining, location);
    }

    internal void NormalizeSplits(DateTimeOffset now) {
        RepairSplitMembership();
        foreach (var group in tabs.Where(t => t.SplitGroupId is not null).GroupBy(t => t.SplitGroupId))
            if (group.Count() < SplitGroupState.MinimumMembers) foreach (var tab in group) { tab.SetSplit(null); tab.MarkPosition(now); }
    }

    /// Files `tabId`, a tab just opened from `origin`, in the folder `origin`
    /// sits in, when it sits in one: among the open tabs for a folder of the
    /// open tabs or a group, and, when `savesInSavedFolder`, as for a new tab
    /// the person asked for, saved with a saved folder. A tab opened from a
    /// saved folder's tab otherwise stays among the open tabs. It goes at the
    /// folder's end, or, when `followsOrigin`, directly after `origin` and its
    /// split and the last of `behind` further down in that folder.
    public void JoinFolderOf(Guid origin, Guid tabId, DateTimeOffset now, bool savesInSavedFolder = false,
        bool followsOrigin = false, IReadOnlySet<Guid>? behind = null) {
        if (tabs.Find(tab => tab.Id == origin) is not { FolderId: { } id } source || folders.Find(f => f.Id == id) is not { } folder) return;
        if (folder.Location.IsDurable && !savesInSavedFolder) return;
        FileTabs([tabId], folder.Location, folder.Id, now,
            before: followsOrigin ? NextInFolder(folder, AfterLast(behind, AfterSplit(source), folder), tabId) : null);
    }

    /// The first tab from `index` on that `folder` holds, however deep, other
    /// than `except`, or null past its last.
    private Guid? NextInFolder(FolderState folder, int index, Guid except) {
        var held = new FolderTree(folders).Subtree(folder.Id);
        return tabs.Skip(index).FirstOrDefault(tab => tab.Id != except && tab.FolderId is { } id && held.Contains(id))?.Id;
    }

    /// Moves the tabs `requested` names, each with its split unless
    /// `detachSplitMembers`, into `folder` or to the top level of `location`,
    /// before the tab `before` or the folder `beforeFolder`, or at its end, in
    /// the order the Space holds them. A folder that holds no tab yet keeps its
    /// place, unless `isNew`: a folder made for them stands where the first of
    /// them was, or, with `inPlaceOf`, one of them, where that tab was, and
    /// they go in as `requested` orders them.
    public void FileTabs(IReadOnlyCollection<Guid> requested, TabPlacement location, Guid? folder,
        DateTimeOffset now, Guid? before = null, Guid? beforeFolder = null, bool detachSplitMembers = false,
        Guid? inPlaceOf = null, bool isNew = false) {
        if (requested.Count == 0 || !location.HoldsFolders) throw new Rejected(new InvalidFolderPlacement());
        foreach (var id in requested) _ = Tab(id);
        var tree = new FolderTree(folders);
        if (folder is { } parent && KnownFolder(parent).Location != location) throw new Rejected(new InvalidFolderPlacement());
        if (beforeFolder is { } sibling && (KnownFolder(sibling).ParentId != folder || KnownFolder(sibling).Location != location))
            throw new Rejected(new InvalidFolderPlacement());
        var selected = requested.ToHashSet();
        var splits = detachSplitMembers ? [] : tabs.Where(t => selected.Contains(t.Id) && t.SplitGroupId is not null)
            .Select(t => t.SplitGroupId!.Value).ToHashSet();
        var members = tabs.Where(t => selected.Contains(t.Id) || t.SplitGroupId is { } s && splits.Contains(s)).ToArray();
        var place = inPlaceOf ?? members[0].Id;
        if (inPlaceOf is not null) members = [.. requested.Select(id => members.Single(t => t.Id == id))];
        var memberIds = members.Select(t => t.Id).ToHashSet();
        var remaining = tabs.Where(t => !memberIds.Contains(t.Id)).ToList();
        // The tab the new folder takes the place of stays there, in it, so an
        // empty folder before that tab stays before it.
        var nextFolders = tree.PreserveOrder([.. memberIds.Where(id => id != inPlaceOf)], tabs);
        var remainingTree = new FolderTree(nextFolders);
        var anchor = beforeFolder is { } target ? remainingTree.TabAnchor(target, remaining) : before;
        if (anchor is { } a && (memberIds.Contains(a) || !remaining.Any(t => t.Id == a && t.Placement == location)))
            throw new Rejected(new InvalidFolderPlacement());
        var predecessors = remainingTree.EmptyPredecessors(beforeFolder, anchor, folder, location, remaining);
        int insertion;
        if (anchor is { } actual) insertion = remaining.FindIndex(t => t.Id == actual);
        else if (folder is { } empty && !isNew && StandingPlace(remainingTree, empty, remaining) is var (standing, earlier)) {
            insertion = standing;
            predecessors.UnionWith(earlier);
        } else if (folder is { } destination && tree.Subtree(destination) is var within
            && remaining.FindLastIndex(t => t.FolderId is { } owner && within.Contains(owner)) is var last && last >= 0) insertion = last + 1;
        else insertion = folder is null ? SectionEnd(remaining, location)
            : tabs.TakeWhile(t => t.Id != place).Count(t => !memberIds.Contains(t.Id));
        if (detachSplitMembers && anchor is null && insertion > 0 && insertion < remaining.Count
            && remaining[insertion].SplitGroupId is { } crossing && remaining[insertion - 1].SplitGroupId == crossing)
            while (insertion < remaining.Count && remaining[insertion].SplitGroupId == crossing) insertion++;
        ValidateInsertion(remaining, insertion);
        nextFolders = Standing(nextFolders, predecessors, members[0].Id);
        // No mutation before all topology and split-boundary checks have passed.
        foreach (var tab in members) {
            tab.Place(location, folder, now, preservesSplit: !detachSplitMembers);
            if (detachSplitMembers) tab.SetSplit(null);
            tab.MarkPosition(now);
        }
        remaining.InsertRange(insertion, members);
        tabs.Clear(); tabs.AddRange(remaining); folders.Clear(); folders.AddRange(nextFolders);
        if (detachSplitMembers) NormalizeSplits(now);
    }

    /// Where the first tab goes into `folder`, which holds none of `remaining`,
    /// for the folder to keep its place in the sidebar, with the empty folders
    /// that stand before it there; or null for a folder that holds a tab. An
    /// empty folder around it keeps its place with it.
    private static (int Index, HashSet<Guid> Before)? StandingPlace(FolderTree tree, Guid folder, List<BrowserTab> remaining) {
        var holding = tree.Holding(remaining.Select(tab => tab.FolderId));
        if (holding.Contains(folder)) return null;
        HashSet<Guid> before = [];
        for (var standing = tree.Folder(folder); ; standing = tree.Folder(standing.ParentId!.Value)) {
            var place = tree.StandsBefore(standing, remaining);
            before.UnionWith(tree.Children(standing.ParentId).TakeWhile(sibling => sibling.Id != standing.Id)
                .Where(sibling => sibling.Location == standing.Location && !holding.Contains(sibling.Id)
                    && tree.StandsBefore(sibling, remaining) == place)
                .Select(sibling => sibling.Id));
            if (standing.ParentId is not { } parent) return (place ?? SectionEnd(remaining, standing.Location), before);
            if (!holding.Contains(parent)) continue;
            var within = tree.Subtree(parent);
            return (place ?? remaining.FindLastIndex(tab => tab.FolderId is { } id && within.Contains(id)) + 1, before);
        }
    }

    /// `source` with the empty folders `earlier` names standing before the tab `tabId`.
    private static List<FolderState> Standing(IReadOnlyList<FolderState> source, HashSet<Guid> earlier, Guid tabId) =>
        [.. source.Select(folder => earlier.Contains(folder.Id) ? folder with { OrderAnchorTabId = tabId } : folder)];

    public void MoveFolder(Guid id, TabPlacement? location, Guid? parent, DateTimeOffset now,
        Guid? beforeFolder = null, Guid? beforeTab = null) {
        var tree = new FolderTree(folders); var source = KnownFolder(id);
        if (parent is { } named && KnownFolder(named).IsGroup) throw new Rejected(new GroupHoldsOnlyTabs(named));
        var movingIds = tree.Subtree(id);
        if (parent is { } p && movingIds.Contains(p)) throw new Rejected(new FolderCycle(id));
        int destinationDepth = parent is { } parentId ? tree.Depth(parentId) + 1 : 0;
        if (destinationDepth + movingIds.Max(tree.Depth) - tree.Depth(id) >= FolderTree.MaximumDepth)
            throw new Rejected(new FolderDepthLimitReached(FolderTree.MaximumDepth));
        var destination = parent is { } owner ? tree.Folder(owner).Location : location ?? source.Location;
        if (!destination.HoldsFolders) throw new Rejected(new InvalidFolderPlacement());
        if (beforeFolder is { } sibling && (movingIds.Contains(sibling) || KnownFolder(sibling).ParentId != parent
            || KnownFolder(sibling).Location != destination)) throw new Rejected(new InvalidFolderPlacement());
        var members = tabs.Where(t => t.FolderId is { } f && movingIds.Contains(f)).ToArray();
        var memberIds = members.Select(t => t.Id).ToHashSet();
        if (beforeTab is { } a && (memberIds.Contains(a) || !tabs.Any(t => t.Id == a && t.Placement == destination)))
            throw new Rejected(new InvalidFolderPlacement());
        var nextFolders = tree.PreserveOrder(memberIds, tabs, movingIds);
        var remaining = tabs.Where(t => !memberIds.Contains(t.Id)).ToList();
        var remainingTree = new FolderTree(nextFolders);
        var anchor = beforeFolder is { } target ? remainingTree.TabAnchor(target, remaining) : beforeTab;
        var predecessors = remainingTree.EmptyPredecessors(beforeFolder, anchor, parent, destination, remaining);
        // A group moved into a folder or out of the open tabs becomes a folder.
        var moving = nextFolders.Where(f => movingIds.Contains(f.Id)).Select(f => f with { Location = destination, ParentId = f.Id == id ? parent : f.ParentId, OrderAnchorTabId = f.Id == id ? anchor : f.OrderAnchorTabId })
            .Select(f => f with { IsGroup = f.IsGroup && FolderTree.PlacesGroup(f.Location, f.ParentId) }).ToArray();
        nextFolders.RemoveAll(f => movingIds.Contains(f.Id));
        var within = parent is { } holder ? tree.Subtree(holder) : [];
        int folderInsertion = beforeFolder is { } bf ? nextFolders.FindIndex(f => f.Id == bf)
            : parent is not null ? nextFolders.FindLastIndex(f => within.Contains(f.Id)) + 1 : nextFolders.Count;
        nextFolders.InsertRange(folderInsertion, moving);
        nextFolders = new FolderTree(nextFolders).DisplayOrder().ToList();
        int insertion;
        if (anchor is { } actual && remaining.FindIndex(t => t.Id == actual) is var at && at >= 0) insertion = at;
        else if (members.Length > 0 && parent is { } empty && StandingPlace(remainingTree, empty, remaining) is var (standing, earlier)) {
            insertion = standing;
            predecessors.UnionWith(earlier);
        } else if (remaining.FindLastIndex(t => t.FolderId is { } f && within.Contains(f)) is var last && last >= 0)
            insertion = last + 1;
        else insertion = SectionEnd(remaining, destination);
        ValidateInsertion(remaining, insertion);
        foreach (var tab in members) { tab.Place(destination, tab.FolderId, now, preservesSplit: true); tab.MarkPosition(now); }
        remaining.InsertRange(insertion, members);
        if (members.Length > 0) nextFolders = Standing(nextFolders, [.. predecessors.Where(f => !movingIds.Contains(f))], members[0].Id);
        tabs.Clear(); tabs.AddRange(remaining); folders.Clear(); folders.AddRange(nextFolders);
    }

    #endregion

    #region Mutators

    /// The tabs the folder holds, however deep, in the Space's order. Refused
    /// with `UnknownFolder` for a folder the Space does not hold.
    public IReadOnlyList<Guid> TabsInFolder(Guid id) {
        var subtree = new FolderTree(folders).Subtree(id);
        return [.. tabs.Where(tab => tab.FolderId is { } folder && subtree.Contains(folder)).Select(tab => tab.Id)];
    }

    /// A folder's name: its trimmed title, or `FolderState.UntitledTitle` for a
    /// blank one.
    private static string FolderName(string name) {
        var trimmed = name.Trim();
        if (trimmed.Length > FolderState.MaximumTitleLength) throw new Rejected(new InvalidName(FolderState.MaximumTitleLength));
        return trimmed.Length == 0 ? FolderState.UntitledTitle : trimmed;
    }

    #endregion
}
