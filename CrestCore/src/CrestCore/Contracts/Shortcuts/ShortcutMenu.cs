namespace CrestCore.Contracts;

/// A menu of the menu bar that holds Crest's commands: its title and its
/// commands in groups, first to last, which a platform separates. Every
/// command that can hold keys sits in exactly one group, so each has a menu
/// item, and a platform whose shortcuts run through its menus runs every chord. Menus are listed in
/// the order the menu bar shows them; a platform adds its own standard menus
/// and items around them, such as the application menu, text editing, window
/// management and help. `All` is append-only.
public sealed class ShortcutMenu {
    #region Static Variables

    public static readonly ShortcutMenu File = new(name: "file", title: "File", symbol: "doc", groups: [
        [BrowserCommand.NewWindow, BrowserCommand.NewBlankWindow, BrowserCommand.NewTab, BrowserCommand.NewQuickWindow,
            BrowserCommand.NewPrivateWindow, BrowserCommand.OpenPageInPrivateWindow],
        [BrowserCommand.OpenFile],
        [BrowserCommand.CloseTabOrWindow, BrowserCommand.CloseWindow],
        [BrowserCommand.PrintPage]
    ]);
    public static readonly ShortcutMenu View = new(name: "view", title: "View", symbol: "eye", groups: [
        [BrowserCommand.ToggleSidebar, BrowserCommand.TogglePageOnly, BrowserCommand.CollapseAllFolders,
            BrowserCommand.ToggleTranslationToolbar],
        [BrowserCommand.ShowHistory, BrowserCommand.ShowArchive, BrowserCommand.ShowDownloads],
        [BrowserCommand.CustomizeLayout]
    ]);
    public static readonly ShortcutMenu Navigate = new(name: "navigate", title: "Navigate", symbol: "safari", groups: [
        [BrowserCommand.OpenLocation],
        [BrowserCommand.Back, BrowserCommand.Forward, BrowserCommand.ReloadPage, BrowserCommand.StopLoading,
            BrowserCommand.ReloadFromOrigin]
    ]);
    public static readonly ShortcutMenu Tabs = new(name: "tabs", title: "Tabs", symbol: "square.on.square", groups: [
        [BrowserCommand.ToggleSelectedTabPinned, BrowserCommand.ToggleSelectedTabSaved,
            BrowserCommand.ReturnToSavedAddress, BrowserCommand.DuplicateTab, BrowserCommand.ReopenClosedTab,
            BrowserCommand.ClearOtherTabs, BrowserCommand.ClearAllTabs, BrowserCommand.ArchiveTab],
        [BrowserCommand.PreviousTab, BrowserCommand.NextTab, BrowserCommand.MostRecentTab,
            BrowserCommand.MostRecentTabBackward],
        [BrowserCommand.SplitWithNextTab, BrowserCommand.FocusNextSplitCard, BrowserCommand.FocusPreviousSplitCard,
            BrowserCommand.MoveSplitCardLeft, BrowserCommand.MoveSplitCardRight, BrowserCommand.RemoveTabFromSplit,
            BrowserCommand.SeparateSplitTabs],
        Numbered(NumberedSelectionTarget.Tab)
    ]);
    public static readonly ShortcutMenu Spaces = new(name: "spaces", title: "Spaces", symbol: "rectangle.3.group", groups: [
        [BrowserCommand.ShowSpaces],
        [BrowserCommand.PreviousSpace, BrowserCommand.NextSpace],
        Numbered(NumberedSelectionTarget.Space)
    ]);
    public static readonly ShortcutMenu Page = new(name: "page", title: "Page", symbol: "globe", groups: [
        [BrowserCommand.ToggleReaderMode, BrowserCommand.ToggleContentBlocking, BrowserCommand.BlockElement,
            BrowserCommand.ShowBlockedElements],
        [BrowserCommand.OpenNextExtension],
        [BrowserCommand.FindInPage, BrowserCommand.FindNext, BrowserCommand.FindPrevious],
        [BrowserCommand.ZoomIn, BrowserCommand.ZoomOut, BrowserCommand.ActualSize],
        [BrowserCommand.CopyPageLink, BrowserCommand.CopyPageLinkAsMarkdown, BrowserCommand.CopyPageTitle,
            BrowserCommand.ShowPageQRCode, BrowserCommand.SharePage, BrowserCommand.ExportPDF, BrowserCommand.SaveWebArchive,
            BrowserCommand.CapturePage],
        [BrowserCommand.ClearSiteCookies, BrowserCommand.ClearSiteCache]
    ]);
    public static readonly ShortcutMenu Develop = new(name: "develop", title: "Develop", symbol: "hammer", groups: [
        [BrowserCommand.ToggleDeveloperToolbar],
        [BrowserCommand.ShowWebInspector]
    ]);

    public static IReadOnlyList<ShortcutMenu> All { get; } = [File, View, Navigate, Tabs, Spaces, Page, Develop];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the menu bar calls the menu.
    [Localized]
    public string Title { get; }

    /// The SF Symbol beside the menu where a menu holds it as a submenu.
    public string Symbol { get; }

    /// The menu's commands in groups, first to last. A platform separates the
    /// groups and leaves out what the device does not offer.
    public IReadOnlyList<IReadOnlyList<BrowserCommand>> Groups { get; }

    #endregion

    #region Constructors

    private ShortcutMenu(string name, string title, string symbol, IReadOnlyList<IReadOnlyList<BrowserCommand>> groups) {
        Name = name;
        Title = title;
        Symbol = symbol;
        Groups = groups;
    }

    #endregion

    #region Actions - Lookup

    public static ShortcutMenu? Named(string? name) => All.FirstOrDefault(menu => menu.Name == name);

    /// The numbered commands that select from `target`, in order.
    private static IReadOnlyList<BrowserCommand> Numbered(NumberedSelectionTarget target) =>
        [.. BrowserCommand.All.Where(command => command.Selects == target)];

    #endregion
}
