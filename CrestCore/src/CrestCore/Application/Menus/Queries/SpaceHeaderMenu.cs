using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of a Space's header in the window `Context` names, on every
/// platform: what the device offers here, with private browsing's note in
/// place of the passwords it turns off. Whether the device's Tidy is ready
/// (`TidyIsReady`), and whether it has enough loose tabs to sort (`CanTidy`),
/// are the platform's to say. `Surface` says whether it picks tabs by tapping
/// and whether a tab can open from it. A locked Space answers no rows.
public sealed record SpaceHeaderMenu(
    Guid WorkspaceId,
    Guid SpaceId,
    CommandContext Context,
    bool TidyIsReady = false,
    bool CanTidy = false,
    SidebarMenuSurface? Surface = null) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (MenuSpace.Unlocked(app, WorkspaceId, Context.WindowId, SpaceId, Surface) is not { } scope) return new([]);
        var subject = new CommandMenuSubject(new(app, Context));
        var platform = scope.Platform;
        var opensTabs = scope.Surface.OpensTabs;
        var menu = new MenuBuilder().Add(subject.Row(BrowserCommand.NewTab, opensTabs))
            .Add(subject.Row(BrowserCommand.ReopenClosedTab, opensTabs));
        if (SpaceMenuAction.SelectTabs.Row(scope) is { } selectTabs) menu.Add(selectTabs).Separator();
        if (platform.SupportsCompactHeaderActions)
            menu.Add(subject.Row(BrowserCommand.NewWindow));
        menu.Add(SpaceMenuAction.NewSavedFolder.Row(scope))
            .Add(subject.Row(BrowserCommand.CollapseAllFolders));
        if (TidyIsReady) menu.Add(SpaceMenuAction.TidyOpenTabs.Row(scope, CanTidy));
        menu.Add(subject.Row(BrowserCommand.ShowHistory));
        if (platform.SupportsCompactHeaderActions && scope.IsPrivate)
            menu.Add(new MenuNoteRow(MenuLabel.PasswordsOffInPrivateBrowsing.Plain(), new SymbolMenuIcon("key.slash")));
        return menu.Add(SpaceMenuAction.ShowPasswords.Row(scope))
            .Add(SpaceMenuAction.ClosePrivateTabs.Row(scope))
            .Add(SpaceMenuAction.OpenSettings.Row(scope))
            .Add(subject.Row(BrowserCommand.ClearOtherTabs))
            .Add(subject.Row(BrowserCommand.ClearAllTabs))
            .Build();
    }

    #endregion
}
