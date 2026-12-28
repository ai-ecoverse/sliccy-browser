using CrestCore.Contracts;

namespace CrestCore.Application;

/// What a selection's menu acts on: the tabs and folders a window's sidebar
/// picked in an unlocked Space, as `SelectionPreview` reads them, which the
/// window keeps itself.
internal sealed class SelectionMenuSubject {
    #region Variables

    /// The Space that holds the picks.
    internal MenuSpace Scope { get; }

    /// The window whose sidebar picked them.
    internal Guid WindowId { get; }

    /// What the picks hold.
    internal SelectedTabs Selected { get; }

    /// What the surface that shows the menu can do for its rows.
    internal SidebarMenuSurface Surface { get; private init; } = SidebarMenuSurface.Full;

    internal Guid WorkspaceId => Scope.WorkspaceId;

    internal Guid SpaceId => Scope.Space.Id;

    /// The picks as the intents that act on them take them.
    internal TabSelection Selection => Selected.Selection;

    /// Every tab the picks hold, those in the picked folders too, as picks of
    /// tabs alone, for what acts on tabs and leaves their folders be.
    internal TabSelection Tabs => HoldsFolders
        ? SelectionPreview.Answer(Scope.Space, [.. Selected.Members.Select(member => member.Id)], []).Selection
        : Selection;

    /// How many tabs the picks hold.
    internal int Count => Selected.Members.Count;

    /// Whether the picks hold a folder, which moves, archives and deletes
    /// whole.
    internal bool HoldsFolders => Selection.FolderIds.Count > 0;

    /// How many the picks are. A group or a folder of the open tabs counts as
    /// its tabs, and a saved folder or an empty one as one item among them.
    internal MenuCountTitle Title {
        get {
            var kept = Scope.Space.Folders.Where(folder => folder.Location.IsDurable).Select(folder => folder.Id).ToHashSet();
            int[] sizes = [.. Selected.Roots.Select(root => !root.Kind.OpensList ? 1 : kept.Contains(root.Id) ? 0
                : SelectionPreview.Answer(Scope.Space, [], [root.Id]).Members.Count)];
            return sizes.Contains(0) ? new(MenuLabel.ItemsSelected, sizes.Sum(size => Math.Max(size, 1)))
                : new(MenuLabel.TabsSelected, Count);
        }
    }

    #endregion

    #region Constructors

    private SelectionMenuSubject(MenuSpace scope, Guid windowId, SelectedTabs selected) {
        Scope = scope;
        WindowId = windowId;
        Selected = selected;
    }

    #endregion

    #region Actions - Reading

    /// The picks `tabIds` and `folderIds` of the unlocked Space `spaceId`, as
    /// the window `windowId` picked them, or null when the window or Space is
    /// gone, the Space is locked, or nothing picked is there any more.
    internal static SelectionMenuSubject? Of(CrestApp app, Guid workspaceId, Guid? windowId, Guid spaceId,
        IReadOnlyList<Guid> tabIds, IReadOnlyList<Guid> folderIds, SidebarMenuSurface? surface = null) {
        if (windowId is not { } window || MenuSpace.Unlocked(app, workspaceId, window, spaceId) is not { } scope) return null;
        var selected = new SelectionPreview(workspaceId, spaceId, tabIds, folderIds).Answer(app);
        return selected.Roots.Count > 0 ? new(scope, window, selected) { Surface = surface ?? SidebarMenuSurface.Full } : null;
    }

    /// The picked tabs and folders outside `placement`'s section, or null when
    /// every one is in it.
    internal SelectionMenuSubject? Outside(TabPlacement placement) {
        var tabs = Scope.Space.Tabs.Where(tab => tab.Placement != placement && Selection.TabIds.Contains(tab.Id));
        var folders = Scope.Space.Folders.Where(folder => folder.Location != placement && Selection.FolderIds.Contains(folder.Id));
        var selected = SelectionPreview.Answer(Scope.Space, [.. tabs.Select(tab => tab.Id)], [.. folders.Select(folder => folder.Id)]);
        return selected.Roots.Count > 0 ? new(Scope, WindowId, selected) { Surface = Surface } : null;
    }

    /// Whether every picked tab is in `placement`'s section.
    internal bool AllIn(TabPlacement placement) => Selected.Members.All(member => member.Placement == placement);

    #endregion
}
