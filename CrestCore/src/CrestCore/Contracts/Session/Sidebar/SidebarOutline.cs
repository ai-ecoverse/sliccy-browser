namespace CrestCore.Contracts;

/// What a Space's sidebar lists, in pieces a platform observes apart: the top level of
/// each section in <see cref="TabPlacement.All"/> order, then the inside of each folder
/// in the order the Space keeps its folders. A list holds its rows whether or not its
/// folder or section is collapsed; <see cref="Shown"/> is what a person sees.
/// <remarks>
/// A Start Page is listed nowhere. A section that holds splits shows the first run of
/// at least <see cref="SplitGroupState.MinimumMembers"/> tabs of one split as one
/// row, and a split folds once. A section that holds folders lists each folder where
/// its first row falls in the Space's tab order; a folder without rows keeps its place
/// before the row holding the tab it anchors to, or else ends its list.
/// </remarks>
public sealed record SidebarOutline(IReadOnlyList<SidebarList> Lists) {
    #region Types

    /// A folder in the order the sidebar lists folders, with how many folders hold it.
    private readonly record struct FolderNode(FolderState Folder, int Depth);

    /// A row before it is placed in a list: the folder its first tab lives in decides
    /// where it goes.
    private readonly record struct Item(Guid Id, SidebarRowKind Kind, Guid? FolderId, IReadOnlyList<Guid> Members) {
        public static Item Of(TabState tab) => new(tab.Id, SidebarRowKind.Tab, tab.FolderId, [tab.Id]);

        public SidebarRow Row(Guid? parentFolderId, int depth) => new(Id, Kind, parentFolderId, depth, Members);
    }

    #endregion

    #region Variables

    /// Collections are owned when constructed or replaced on a copy.
    public IReadOnlyList<SidebarList> Lists {
        get;
        init => field = [.. value];
    } = [.. Lists];

    #endregion

    #region Actions - Building

    /// The outline a Space with these tabs and folders shows.
    public static SidebarOutline Of(IReadOnlyList<TabState> tabs, IReadOnlyList<FolderState> folders) {
        ArgumentNullException.ThrowIfNull(tabs);
        ArgumentNullException.ThrowIfNull(folders);
        var nodes = FolderNodes(folders);
        var insides = new Dictionary<Guid, List<SidebarRow>>();
        var tops = new List<(TabPlacement Section, IReadOnlyList<SidebarRow> Rows)>(TabPlacement.All.Count);
        foreach (var section in TabPlacement.All) {
            var listed = new List<TabState>();
            foreach (var tab in tabs)
                if (tab.Placement == section && !tab.IsStartPage) listed.Add(tab);
            var items = Fold(listed, section.HoldsSplits);
            IReadOnlyList<SidebarRow> top = section.HoldsFolders
                ? [.. Nest(section, items, listed, nodes, insides)]
                : [.. items.Select(item => item.Row(parentFolderId: null, depth: 0))];
            tops.Add((section, top));
        }
        var counts = TabCounts(insides);
        var lists = new List<SidebarList>(TabPlacement.All.Count + folders.Count);
        foreach (var (section, top) in tops)
            lists.Add(new SidebarList(section, FolderId: null, top) { DescendantTabCount = TabCount(top, counts) });
        var seen = new HashSet<Guid>();
        foreach (var folder in folders)
            if (seen.Add(folder.Id))
                lists.Add(new SidebarList(folder.Location, folder.Id, insides.TryGetValue(folder.Id, out var rows) ? [.. rows] : []) {
                    DescendantTabCount = counts.GetValueOrDefault(folder.Id)
                });
        return new([.. lists]);
    }

    /// How many tabs the inside of each folder of `insides` holds, its own
    /// folders' included, counted once each in one pass from the deepest up.
    /// A folder met again on its own way down counts nothing there, so no
    /// shape of folders can count forever.
    private static Dictionary<Guid, int> TabCounts(Dictionary<Guid, List<SidebarRow>> insides) {
        var counts = new Dictionary<Guid, int>(insides.Count);
        int Count(Guid folderId) {
            if (counts.TryGetValue(folderId, out int counted)) return counted;
            counts[folderId] = 0;
            int total = 0;
            if (insides.TryGetValue(folderId, out var rows))
                foreach (var row in rows) total += row.Kind.OpensList ? Count(row.Id) : row.Members.Count;
            return counts[folderId] = total;
        }
        foreach (var folderId in insides.Keys) Count(folderId);
        return counts;
    }

    /// How many tabs `rows` hold, with the inside of each folder among them
    /// as `counts` holds it.
    private static int TabCount(IReadOnlyList<SidebarRow> rows, Dictionary<Guid, int> counts) {
        int total = 0;
        foreach (var row in rows) total += row.Kind.OpensList ? counts.GetValueOrDefault(row.Id) : row.Members.Count;
        return total;
    }

    /// The folders the sidebar can list, top-level folders first in the Space's order,
    /// each followed by its own folders, as deep as a folder may nest.
    private static List<FolderNode> FolderNodes(IReadOnlyList<FolderState> folders) {
        var children = new Dictionary<Guid, List<FolderState>>();
        var roots = new List<FolderState>();
        var known = new HashSet<Guid>();
        foreach (var folder in folders) {
            if (!known.Add(folder.Id)) continue;
            if (folder.ParentId is { } parent) {
                if (!children.TryGetValue(parent, out var siblings)) children[parent] = siblings = [];
                siblings.Add(folder);
            } else {
                roots.Add(folder);
            }
        }
        var nodes = new List<FolderNode>(folders.Count);
        var visited = new HashSet<Guid>();
        void Append(FolderState folder, int depth) {
            if (depth >= FolderState.MaximumDepth || !visited.Add(folder.Id)) return;
            nodes.Add(new(folder, depth));
            if (children.TryGetValue(folder.Id, out var inside))
                foreach (var child in inside) Append(child, depth + 1);
        }
        foreach (var root in roots) Append(root, 0);
        return nodes;
    }

    /// A section's tabs as the rows they show, in order. When the section holds splits,
    /// the first run of enough tabs of one split is one row, and a split folds once:
    /// a later run of it shows as plain tabs.
    private static List<Item> Fold(List<TabState> listed, bool holdsSplits) {
        var items = new List<Item>(listed.Count);
        HashSet<Guid>? folded = null;
        int index = 0;
        while (index < listed.Count) {
            var tab = listed[index];
            if (!holdsSplits || tab.SplitGroupId is not { } group || folded?.Contains(group) == true) {
                items.Add(Item.Of(tab));
                index++;
                continue;
            }
            int end = index + 1;
            while (end < listed.Count && listed[end].SplitGroupId == group) end++;
            if (end - index >= SplitGroupState.MinimumMembers) {
                IReadOnlyList<Guid> members = [.. listed[index..end].Select(member => member.Id)];
                items.Add(new Item(group, SidebarRowKind.Split, tab.FolderId, members));
                (folded ??= []).Add(group);
            } else {
                for (int member = index; member < end; member++) items.Add(Item.Of(listed[member]));
            }
            index = end;
        }
        return items;
    }

    /// Places a section's rows in its top level and its folders' insides, which it adds
    /// to `insides`, and answers the top level. Each row goes inside the folder of its
    /// first tab, and each folder on its way there takes the place of that row in its
    /// own parent the first time a row reaches it. A folder no row reaches goes before
    /// the row that holds, or the folder that contains, the tab it anchors to, or else
    /// last. A row whose folder the section does not hold is listed nowhere.
    private static List<SidebarRow> Nest(TabPlacement section, List<Item> items, List<TabState> listed, List<FolderNode> nodes,
        Dictionary<Guid, List<SidebarRow>> insides) {
        var byId = new Dictionary<Guid, FolderNode>();
        var paths = new Dictionary<Guid, Guid[]>();
        foreach (var node in nodes) {
            if (node.Folder.Location != section) continue;
            byId[node.Folder.Id] = node;
            paths[node.Folder.Id] = node.Folder.ParentId is { } parent && paths.TryGetValue(parent, out var above)
                ? [.. above, node.Folder.Id]
                : [node.Folder.Id];
        }
        var top = new List<SidebarRow>();
        List<SidebarRow> Rows(Guid? folderId) {
            if (folderId is not { } id) return top;
            if (!insides.TryGetValue(id, out var rows)) insides[id] = rows = [];
            return rows;
        }
        var reached = new HashSet<Guid>();
        foreach (var item in items) {
            Guid[] path = [];
            if (item.FolderId is { } folderId) {
                if (!paths.TryGetValue(folderId, out var found)) continue;
                path = found;
            }
            Guid? above = null;
            foreach (var id in path) {
                if (reached.Add(id)) Rows(above).Add(FolderRow(byId[id], above));
                above = id;
            }
            Rows(item.FolderId).Add(item.Row(item.FolderId, item.FolderId is { } parent ? byId[parent].Depth + 1 : 0));
        }
        Dictionary<Guid, Guid?>? tabFolders = null;
        foreach (var node in nodes) {
            var folder = node.Folder;
            if (folder.Location != section || reached.Contains(folder.Id)) continue;
            if (folder.ParentId is { } parent && !byId.ContainsKey(parent)) continue;
            var rows = Rows(folder.ParentId);
            int index = -1;
            if (folder.OrderAnchorTabId is { } anchor) {
                tabFolders ??= listed.ToDictionary(tab => tab.Id, tab => tab.FolderId);
                Guid[] anchorPath = tabFolders.TryGetValue(anchor, out var anchorFolder) && anchorFolder is { } id
                    && paths.TryGetValue(id, out var found) ? found : [];
                index = rows.FindIndex(row => row.Kind.OpensList ? anchorPath.Contains(row.Id) : row.Members.Contains(anchor));
            }
            rows.Insert(index < 0 ? rows.Count : index, FolderRow(node, folder.ParentId));
        }
        return top;
    }

    private static SidebarRow FolderRow(FolderNode node, Guid? parentFolderId) =>
        new(node.Folder.Id, SidebarRowKind.Folder, parentFolderId, node.Depth, []);

    #endregion

    #region Actions - Reading

    /// Where each tab and folder falls in the sidebar's order, counting from
    /// zero: each section in turn, and each folder followed by its inside, collapsed or
    /// not. A Start Page has no place.
    public Dictionary<Guid, int> Positions() {
        var positions = new Dictionary<Guid, int>();
        foreach (var id in Walk(_ => true, _ => true)) positions.TryAdd(id, positions.Count);
        return positions;
    }

    /// The tabs and folders a person sees, in order: the sections
    /// <paramref name="isSectionExpanded"/> answers for, skipping the inside of every folder
    /// of <paramref name="folders"/> that is collapsed.
    public IEnumerable<Guid> Shown(IReadOnlyList<FolderState> folders, Func<TabPlacement, bool> isSectionExpanded) {
        ArgumentNullException.ThrowIfNull(folders);
        ArgumentNullException.ThrowIfNull(isSectionExpanded);
        var collapsed = Collapsed(folders);
        return Walk(isSectionExpanded, id => !collapsed.Contains(id));
    }

    /// The tab a Space with <paramref name="tabs"/>, the tabs this outline lists,
    /// falls back to: by <see cref="TabPlacement.Fallback"/>, in the Space's tab order, among
    /// the tabs a person sees, as <see cref="Shown"/> answers, and its Start Pages, which have
    /// no row. Null when none is seen, so a tab inside a collapsed folder or section is never
    /// chosen.
    public Guid? FallbackTab(IReadOnlyList<TabState> tabs, IReadOnlyList<FolderState> folders,
        Func<TabPlacement, bool> isSectionExpanded) {
        ArgumentNullException.ThrowIfNull(tabs);
        var shown = Shown(folders, isSectionExpanded).ToHashSet();
        TabState[] seen = [.. tabs.Where(tab => tab.IsStartPage || shown.Contains(tab.Id))];
        return TabPlacement.Fallback([.. seen.Select(tab => tab.Placement)]) is { } index ? seen[index].Id : null;
    }

    /// The rows a person steps through, in the order the sidebar shows them: each
    /// tab and split row of the sections <paramref name="isSectionExpanded"/> answers for,
    /// skipping the inside of every folder of <paramref name="folders"/> that is collapsed.
    /// A split is one stop; a folder and a Start Page are none. Where <paramref name="kept"/>
    /// answers which tabs a collapsed folder keeps under its row, the rows that show them are
    /// stops too, however deep inside it they are.
    internal SidebarStops Stops(IReadOnlyList<FolderState> folders, Func<TabPlacement, bool> isSectionExpanded,
        Func<FolderState, IReadOnlySet<Guid>>? kept = null) {
        ArgumentNullException.ThrowIfNull(folders);
        ArgumentNullException.ThrowIfNull(isSectionExpanded);
        var collapsed = folders.Where(folder => folder.IsCollapsed).DistinctBy(folder => folder.Id).ToDictionary(folder => folder.Id);
        return new(this, [.. Rows(isSectionExpanded, id => !collapsed.ContainsKey(id),
            id => kept is not null && collapsed.TryGetValue(id, out var folder) ? kept(folder) : null).Where(row => !row.Kind.OpensList)]);
    }

    /// Every row of `section`, in order, each folder's row followed by its
    /// inside, collapsed or not.
    internal IEnumerable<SidebarRow> EveryRow(TabPlacement section) => Rows(listed => listed == section, _ => true);

    private static HashSet<Guid> Collapsed(IReadOnlyList<FolderState> folders) =>
        folders.Where(folder => folder.IsCollapsed).Select(folder => folder.Id).ToHashSet();

    private IEnumerable<Guid> Walk(Func<TabPlacement, bool> isSectionExpanded, Func<Guid, bool> isFolderExpanded) =>
        Rows(isSectionExpanded, isFolderExpanded).SelectMany(row => row.Listed);

    /// Every row of the sections `isSectionExpanded` answers for, in order, each
    /// folder row followed by its inside when `isFolderExpanded` answers for it,
    /// or else by the rows inside it that show a tab `kept` answers for it.
    private IEnumerable<SidebarRow> Rows(Func<TabPlacement, bool> isSectionExpanded, Func<Guid, bool> isFolderExpanded,
        Func<Guid, IReadOnlySet<Guid>?>? kept = null) {
        var insides = new Dictionary<Guid, SidebarList>();
        foreach (var list in Lists)
            if (list.FolderId is { } id) insides.TryAdd(id, list);
        IEnumerable<SidebarRow> List(IReadOnlyList<SidebarRow> rows) {
            foreach (var row in rows) {
                yield return row;
                if (!row.Kind.OpensList || !insides.TryGetValue(row.Id, out var inside)) continue;
                var shown = isFolderExpanded(row.Id) ? List(inside.Rows) : kept?.Invoke(row.Id) is { } tabs ? Keeping(inside.Rows, tabs) : [];
                foreach (var nested in shown) yield return nested;
            }
        }
        // A folder inside a closed one shows only the way to what that one keeps.
        IEnumerable<SidebarRow> Keeping(IReadOnlyList<SidebarRow> rows, IReadOnlySet<Guid> tabs) => rows.SelectMany(row =>
            !row.Kind.OpensList ? row.Members.Any(tabs.Contains) ? [row] : []
            : insides.TryGetValue(row.Id, out var inside) ? Keeping(inside.Rows, tabs) : Enumerable.Empty<SidebarRow>());
        return Lists.Where(list => list.FolderId is null && isSectionExpanded(list.Section)).SelectMany(list => List(list.Rows));
    }

    #endregion

    #region Actions - Changes

    /// Whether two versions of a Space's tabs and folders list the same outline,
    /// read without building either: the same tabs and folders in the same order, each
    /// with the same place, folder, split and Start Page state, and each folder with the
    /// same section, parent and anchor. A new title, address or icon lists the same.
    public static bool ListsAlike(IReadOnlyList<TabState> tabs, IReadOnlyList<TabState> otherTabs, IReadOnlyList<FolderState> folders,
        IReadOnlyList<FolderState> otherFolders) {
        ArgumentNullException.ThrowIfNull(tabs);
        ArgumentNullException.ThrowIfNull(otherTabs);
        ArgumentNullException.ThrowIfNull(folders);
        ArgumentNullException.ThrowIfNull(otherFolders);
        if (ReferenceEquals(tabs, otherTabs) && ReferenceEquals(folders, otherFolders)) return true;
        if (tabs.Count != otherTabs.Count || folders.Count != otherFolders.Count) return false;
        for (int index = 0; index < tabs.Count; index++) {
            var tab = tabs[index];
            var other = otherTabs[index];
            if (ReferenceEquals(tab, other)) continue;
            if (tab.Id != other.Id || tab.Placement != other.Placement || tab.FolderId != other.FolderId
                || tab.SplitGroupId != other.SplitGroupId || tab.IsStartPage != other.IsStartPage) return false;
        }
        for (int index = 0; index < folders.Count; index++) {
            var folder = folders[index];
            var other = otherFolders[index];
            if (ReferenceEquals(folder, other)) continue;
            if (folder.Id != other.Id || folder.Location != other.Location || folder.ParentId != other.ParentId
                || folder.OrderAnchorTabId != other.OrderAnchorTabId) return false;
        }
        return true;
    }

    /// The lists of this outline that <paramref name="previous"/> lacks or holds
    /// otherwise, and the folders whose lists this outline no longer has.
    public (IReadOnlyList<SidebarList> Changed, IReadOnlyList<Guid> RemovedFolderIds) Since(SidebarOutline previous) {
        ArgumentNullException.ThrowIfNull(previous);
        var sections = new Dictionary<TabPlacement, SidebarList>();
        var folders = new Dictionary<Guid, SidebarList>();
        foreach (var list in previous.Lists) {
            if (list.FolderId is { } id) folders.TryAdd(id, list);
            else sections.TryAdd(list.Section, list);
        }
        var changed = new List<SidebarList>();
        var kept = new HashSet<Guid>();
        foreach (var list in Lists) {
            SidebarList? was;
            if (list.FolderId is { } id) {
                kept.Add(id);
                was = folders.GetValueOrDefault(id);
            } else {
                was = sections.GetValueOrDefault(list.Section);
            }
            if (was is null || !was.Equals(list)) changed.Add(list);
        }
        return ([.. changed], [.. folders.Keys.Where(id => !kept.Contains(id))]);
    }

    #endregion

    #region Actions - Equality

    public bool Equals(SidebarOutline? other) => other is not null && Lists.SequenceEqual(other.Lists);

    public override int GetHashCode() => Lists.Count;

    #endregion
}
