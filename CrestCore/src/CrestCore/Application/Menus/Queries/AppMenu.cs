using CrestCore.Application;

namespace CrestCore.Contracts;

/// The application menu of a platform without a menu bar, which its window
/// opens from Crest's mark at its top left, or with Alt alone: the Mac's menu
/// bar (`BrowserMacMenuBar`) folded into one menu, read where `Context` says,
/// as the row a person picks is run. The application menu's
/// rows lead it, About, Check for Updates and Settings, with Quit Crest
/// ending them as it ends the Mac's application menu, then each menu of the
/// menu bar as a submenu in the Mac's order, with Edit after File and Window
/// after the rest, and the platform's standard rows where the Mac keeps them:
/// text editing and Find under Edit, full screen at the end of View. The Help
/// menu's Getting Started ends it. `IsFullScreen` and `IsMaximized` say what
/// the window is in, which names its rows, and whether the device can check
/// for updates now (`CanCheckForUpdates`) is the platform's to say. A platform
/// with a menu bar answers no rows, since it lays out its own, as
/// `AppMenuReadings` says.
public sealed record AppMenu(CommandContext Context, bool CanCheckForUpdates = true, bool IsFullScreen = false,
    bool IsMaximized = false) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (app.Device.Platform.SupportsMenuBar) return new([]);
        var subject = new CommandMenuSubject(new(app, Context));
        var menu = new MenuBuilder()
            .Add(AppMenuAction.About.Row(subject))
            .Add(AppMenuAction.CheckForUpdates.Row(subject, CanCheckForUpdates))
            .Separator()
            .Add(AppMenuAction.Settings.Row(subject))
            .Add(AppMenuAction.StopAllAgents.Row(subject))
            .Separator()
            .Add(StandardMenuAction.Quit.Row())
            .Separator();
        foreach (var shortcuts in ShortcutMenu.All) {
            menu.Submenu(new MenuShortcutMenuTitle(shortcuts), new SymbolMenuIcon(shortcuts.Symbol), commands => {
                AddCommands(commands, shortcuts, subject);
                if (shortcuts == ShortcutMenu.View) commands
                    .Add(subject.Row(BrowserCommand.ToggleReaderMode))
                    .Separator().Add(StandardMenuAction.ToggleFullScreen.Row(IsFullScreen));
            });
            if (shortcuts == ShortcutMenu.File) menu.Submenu(MenuLabel.Edit, "pencil", edit => AddEditing(edit, subject));
        }
        return menu
            .Submenu(MenuLabel.Window, "macwindow", window => window
                .Add(StandardMenuAction.Minimize.Row())
                .Add(StandardMenuAction.Zoom.Row(IsMaximized))
                .Separator()
                .Add(StandardMenuAction.BringAllToFront.Row()))
            .Separator()
            .Add(AppMenuAction.GettingStarted.Row(subject))
            .Build();
    }

    #endregion

    #region Actions - Menus

    /// Adds the commands of `shortcuts` to `commands` in their groups, with
    /// the rows the menu bar keeps among them: Translate Page leads Page, and
    /// a row for each engine the page may move to ends it.
    private static void AddCommands(MenuBuilder commands, ShortcutMenu shortcuts, CommandMenuSubject subject) {
        if (shortcuts == ShortcutMenu.Page) commands.Add(AppMenuAction.TranslatePage.Row(subject));
        foreach (var group in shortcuts.Groups)
            commands.Separator().Add(group.Select(subject.Row));
        if (shortcuts == ShortcutMenu.Page) commands.Separator().Add(OpenInEngineChoice.Rows(subject));
    }

    /// The Edit menu as the Mac's holds it: Undo and Redo, the clipboard's
    /// rows and Select All, then Find with Crest's own find bar. The Mac's
    /// text services, such as spelling and substitutions, are its system's.
    private static void AddEditing(MenuBuilder edit, CommandMenuSubject subject) => edit
        .Add(StandardMenuAction.Undo.Row())
        .Add(StandardMenuAction.Redo.Row())
        .Separator()
        .Add(StandardMenuAction.Cut.Row())
        .Add(StandardMenuAction.Copy.Row())
        .Add(StandardMenuAction.Paste.Row())
        .Add(StandardMenuAction.PasteAndMatchStyle.Row())
        .Add(StandardMenuAction.Delete.Row())
        .Add(StandardMenuAction.SelectAll.Row())
        .Separator()
        .Submenu(MenuLabel.Find, "magnifyingglass", find => find
            .Add(subject.Row(BrowserCommand.FindInPage, MenuLabel.FindEllipsis.Plain()))
            .Add(subject.Row(BrowserCommand.FindNext))
            .Add(subject.Row(BrowserCommand.FindPrevious)));

    #endregion
}
