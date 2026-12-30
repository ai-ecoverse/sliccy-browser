using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of the back or forward control of the page `PageId`, or of none, in
/// the window `WindowId`: the pages that way, nearest first, or a note that
/// there are none, then the full history. A page outside any browser window,
/// such as a Quick Window's, names none, and its full history always opens,
/// since the platform brings a browser window forward for it.
public sealed record NavigationHistoryMenu(Guid? WindowId, Guid? PageId, HistoryMenuDirection Direction) : Query<MenuAnswer> {
    #region Static Variables

    /// The most entries one direction of a page's history lists, nearest first,
    /// as Chromium's back and forward menus do. Farther entries stay a Back or
    /// Forward away, and History keeps every visit.
    private const int ListedLimit = 12;

    private static readonly MenuIcon PageIcon = new SymbolMenuIcon("globe");

    #endregion

    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        var entries = Entries(app)
            .Take(ListedLimit)
            .Select(Listed)
            .OfType<(Guid PageId, Guid Id, string Title, string Address)>()
            .ToList();
        var menu = new MenuBuilder();
        if (entries.Count == 0) menu.Add(new MenuNoteRow(Direction.EmptyLabel.Plain(), PageIcon));
        menu.Add(entries.Select(entry => new MenuActionRow(new MenuLiteralTitle(entry.Title), PageIcon,
            new HistoryEntryChoice(entry.PageId, entry.Id), Hint: entry.Address)));
        var subject = new CommandMenuSubject(new(app, new CommandContext(WindowId, PageId, InterfaceLayoutDirection.LeftToRight)));
        var full = subject.Row(BrowserCommand.ShowHistory, MenuLabel.ShowFullHistory.Plain());
        return menu.Separator()
            .Add(WindowId is null && full is MenuActionRow row ? row with { IsEnabled = true } : full)
            .Build();
    }

    /// The pages that way, nearest first, each with the page whose history it is.
    private IEnumerable<(Guid PageId, PageHistoryEntry Entry)> Entries(CrestApp app) => PageId is { } pageId
        ? Direction.Entries(new PageHistoryEntries(pageId).Answer(app)).Select(entry => (pageId, entry)) : [];

    private static (Guid PageId, Guid Id, string Title, string Address)? Listed((Guid PageId, PageHistoryEntry Entry) listed) {
        var (pageId, entry) = listed;
        if (!Uri.TryCreate(entry.Url, UriKind.Absolute, out var uri)) return null;
        var title = entry.Title.Trim();
        var label = title.Length > 0 ? title : string.IsNullOrEmpty(uri.Host) ? uri.AbsoluteUri : uri.Host;
        return (pageId, entry.Id, label, uri.AbsoluteUri);
    }

    #endregion
}
