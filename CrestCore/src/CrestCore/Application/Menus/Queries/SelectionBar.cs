using CrestCore.Application;

namespace CrestCore.Contracts;

/// The header's title and the bar's buttons in the window `WindowId` while its
/// sidebar picks by tapping in a Space (`TabIds`, `FolderIds`): Save, Group,
/// Move, Archive and More, which act on the picks through the rows of
/// `SelectionContextMenu`. The bar holds all five whatever is picked, so none
/// moves from under a finger: one that cannot act is off, as every one is
/// while nothing is picked, the picks are gone or the Space is locked.
public sealed record SelectionBar(Guid WorkspaceId, Guid WindowId, Guid SpaceId, IReadOnlyList<Guid> TabIds,
    IReadOnlyList<Guid> FolderIds) : Query<SelectionBarAnswer> {
    #region Static Variables

    /// What a button acts on while there is nothing to act on.
    private static readonly TabSelection NoPicks = new([], [], []);

    #endregion

    #region Actions - Answering

    internal override SelectionBarAnswer Answer(CrestApp app) {
        var subject = SelectionMenuSubject.Of(app, WorkspaceId, WindowId, SpaceId, TabIds, FolderIds);
        var unsaved = subject?.Outside(TabPlacement.Saved);
        var title = subject?.Title;
        return new(title ?? MenuLabel.SelectTabs.Plain(), title?.Count ?? 0, [
            Button(unsaved, Saving(unsaved), MenuLabel.Save),
            Submenu(MenuLabel.Group, SelectionMenuAction.NewGroup.Symbol, Containers(subject)),
            Submenu(MenuLabel.Move, "square.grid.2x2", Destinations(subject)),
            Button(subject, SelectionMenuAction.Archive, MenuLabel.Archive),
            Submenu(MenuLabel.More, "ellipsis", Others(subject))
        ]);
    }

    #endregion

    #region Actions - Buttons

    /// The button titled `label` that does what `action` does to the picks,
    /// on while their menu would hold it enabled.
    private MenuActionRow Button(SelectionMenuSubject? subject, SelectionMenuAction action, MenuLabel label) => new(label.Plain(),
        new SymbolMenuIcon(action.Symbol), new SelectionMenuChoice(WorkspaceId, SpaceId, subject?.Selection ?? NoPicks, action),
        subject is not null && action.IsEnabled(subject), action.IsDestructive);

    /// The button titled `label` that opens `items`, on while one of them is.
    private static MenuSubmenuRow Submenu(MenuLabel label, string symbol, MenuBuilder items) {
        var rows = items.Build().Rows;
        return new(label.Plain(), new SymbolMenuIcon(symbol), rows, rows.OfType<MenuActionRow>().Any(row => row.IsEnabled));
    }

    /// What Save does to `unsaved`, the picks that are not saved yet: it moves
    /// them whole when they hold a folder. Picks already saved stay in place.
    private static SelectionMenuAction Saving(SelectionMenuSubject? unsaved) =>
        unsaved is { HoldsFolders: true } ? SelectionMenuAction.MoveToSavedTabs : SelectionMenuAction.Save;

    /// What Group makes to hold the picks: always the same three.
    private MenuBuilder Containers(SelectionMenuSubject? subject) => new MenuBuilder()
        .Add(new[] { SelectionMenuAction.NewGroup, SelectionMenuAction.NewCurrentTabsFolder, SelectionMenuAction.NewSavedFolder }
            .Select(action => Button(subject, action, action.Label)));

    /// The Spaces that Move takes the picks to, a folder whole.
    private static MenuBuilder Destinations(SelectionMenuSubject? subject) {
        var menu = new MenuBuilder();
        if (subject is null) return menu;
        menu.Add(new MenuSectionHeaderRow(MenuLabel.MoveToSpace.Plain()));
        SelectionToSpaceChoice.AddRows(menu, subject);
        return menu;
    }

    /// What else the picks offer. A picked folder leaves the saved tabs and is
    /// deleted whole; every other row acts on the tabs inside it.
    private static MenuBuilder Others(SelectionMenuSubject? subject) {
        var menu = new MenuBuilder();
        if (subject is null) return menu;
        return menu.Add(SelectionMenuAction.CopyLinks.Row(subject))
            .Add(SelectionMenuAction.Unpin.Row(subject))
            .Add(SelectionMenuAction.Pin.Row(subject))
            .Add(SelectionMenuAction.Unsave.Row(subject))
            .Add(subject.Outside(TabPlacement.Current) is { HoldsFolders: true } kept ? SelectionMenuAction.MoveToCurrentTabs.Row(kept) : null)
            .Add(SelectionMenuAction.CombineInSplitView.Row(subject))
            .Add(SelectionMenuAction.SeparateSplits.Row(subject))
            .Separator()
            .Add(SelectionMenuAction.Duplicate.Row(subject))
            .Add(SelectionMenuAction.Unload.Row(subject))
            .Separator()
            .Add(SelectionMenuAction.Delete.Row(subject));
    }

    #endregion
}
