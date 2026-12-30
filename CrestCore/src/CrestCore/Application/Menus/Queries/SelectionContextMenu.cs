using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of the tabs and folders the sidebar of the window `WindowId`
/// picked in a Space (`TabIds`, `FolderIds`): what the picks hold, then what moves,
/// keeps, copies, archives or deletes them, each enabled only when the core
/// would take it. A picked folder moves, archives and deletes whole, and every
/// other row acts on the tabs inside it, so only a group, which holds tabs
/// alone, is not offered to picks that hold one. A locked Space, or picks that
/// are gone, answer no rows.
public sealed record SelectionContextMenu(Guid WorkspaceId, Guid WindowId, Guid SpaceId, IReadOnlyList<Guid> TabIds,
    IReadOnlyList<Guid> FolderIds, SidebarMenuSurface? Surface = null) : Query<MenuAnswer> {
    #region Static Variables

    private static readonly MenuIcon NoteIcon = new SymbolMenuIcon("checkmark.circle.fill");

    #endregion

    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (SelectionMenuSubject.Of(app, WorkspaceId, WindowId, SpaceId, TabIds, FolderIds, Surface) is not { } subject) return new([]);
        var space = subject.Scope.Space;
        var menu = new MenuBuilder();
        menu.Add(new MenuNoteRow(subject.Title, NoteIcon))
            .Separator()
            .Add(SelectionMenuAction.CopyLinks.Row(subject))
            .Separator()
            .Add(SelectionMenuAction.Unpin.Row(subject))
            .Add(SelectionMenuAction.Pin.Row(subject))
            .Add(SelectionMenuAction.Unsave.Row(subject))
            .Add(SelectionMenuAction.Save.Row(subject))
            .Add(SelectionMenuAction.MoveToCurrentTabs.Row(subject))
            .Add(SelectionMenuAction.MoveToSavedTabs.Row(subject));
        if (!subject.HoldsFolders) {
            menu.Submenu(MenuLabel.MoveToGroup, "rectangle.stack.badge.plus", groups => groups
                .Add(SelectionMenuAction.NewGroup.Row(subject))
                .Add(space.FolderChoices(TabPlacement.Current).Where(choice => choice.Folder.IsGroup)
                    .Select(choice => SelectionToFolderChoice.Row(subject, choice.Folder, new MenuLiteralTitle(choice.Folder.Title),
                        FolderKind.Group.Icon(choice.Folder)))));
        }
        menu.Submenu(MenuLabel.MoveToFolder, "folder", folders => folders
            .Add(SelectionMenuAction.NewCurrentTabsFolder.Row(subject))
            .Add(SelectionMenuAction.NewSavedFolder.Row(subject))
            .Add(SelectionMenuAction.SaveToSavedTabs.Row(subject))
            .Add(space.FolderChoices(TabPlacement.Saved, TabPlacement.Current)
                .Where(choice => !choice.Folder.IsGroup && !subject.Selection.FolderIds.Contains(choice.Folder.Id))
                .Select(choice => SelectionToFolderChoice.Row(subject, choice.Folder, new MenuLiteralTitle(choice.PathTitle),
                    choice.Folder.MenuArtwork))));
        return menu.Submenu(MenuLabel.MoveToSpace, "square.grid.2x2", spaces => SelectionToSpaceChoice.AddRows(spaces, subject))
            .Add(SelectionMenuAction.CombineInSplitView.Row(subject))
            .Add(SelectionMenuAction.SeparateSplits.Row(subject))
            .Separator()
            .Add(SelectionMenuAction.KeepPagesLoaded.Row(subject))
            .Add(SelectionMenuAction.StopKeepingPagesLoaded.Row(subject))
            .Add(SelectionMenuAction.Duplicate.Row(subject))
            .Add(SelectionMenuAction.Unload.Row(subject))
            .Add(SelectionMenuAction.Archive.Row(subject))
            .Add(SelectionMenuAction.Delete.Row(subject))
            .Separator()
            .Add(SelectionMenuAction.SelectAllTabs.Row(subject))
            .Add(SelectionMenuAction.SelectAllItems.Row(subject))
            .Add(SelectionMenuAction.DeselectAll.Row(subject))
            .Build();
    }

    #endregion
}
