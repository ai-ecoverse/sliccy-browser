using CrestCore.Application;

namespace CrestCore.Contracts;

/// A filter of a utility list. Archive filters mirror `ArchiveFilterGroup`,
/// the recent filters History and the Library offer check how recently a row
/// was visited, archived or downloaded against the person's local calendar,
/// and Downloads filters ask each download's `DownloadPhase`. Matches the
/// Mac's `BrowserUtilityListFilter`. `All` is append-only, since a filter
/// travels as its index.
public sealed class UtilityFilter {
    #region Static Variables

    public static readonly UtilityFilter Everything = new(name: "all", title: "All", symbol: "line.3.horizontal.decrease",
        passes: (_, _) => true);

    public static readonly UtilityFilter ArchiveClosed = ForArchive(ArchiveFilterGroup.Closed);
    public static readonly UtilityFilter ArchiveAutomatic = ForArchive(ArchiveFilterGroup.Automatic);
    public static readonly UtilityFilter ArchiveSynced = ForArchive(ArchiveFilterGroup.Synced);
    public static readonly UtilityFilter ArchiveQuickWindow = ForArchive(ArchiveFilterGroup.QuickWindow);

    /// Rows from today, which midnight ends.
    public static readonly UtilityFilter RecentToday = new(name: "recent.today", title: "Today", symbol: "calendar",
        passes: (entry, calendar) => calendar.IsSameDay(entry.Date));
    public static readonly UtilityFilter RecentPastWeek = new(name: "recent.pastWeek", title: "Past Week",
        symbol: "calendar.badge.clock",
        passes: (entry, calendar) => entry.Date >= calendar.PastWeekCutoff,
        expiry: (entry, _) => entry.Date.AddDays(7));
    public static readonly UtilityFilter RecentPastMonth = new(name: "recent.pastMonth", title: "Past Month",
        symbol: "calendar.badge.clock",
        passes: (entry, calendar) => entry.Date >= calendar.PastMonthCutoff,
        expiry: (entry, calendar) => entry.Date.ToOffset(calendar.UtcOffset).AddMonths(1));

    public static readonly UtilityFilter DownloadsInProgress = ForDownloadPhase(name: "downloads.inProgress", title: "In Progress",
        symbol: "arrow.down.circle", matches: phase => phase.IsLive);
    public static readonly UtilityFilter DownloadsFinished = ForDownloadPhase(name: "downloads.finished", title: "Finished",
        symbol: "checkmark.circle.fill", matches: phase => phase.IsComplete);
    public static readonly UtilityFilter DownloadsNeedsAttention = ForDownloadPhase(name: "downloads.needsAttention",
        title: "Needs Attention", symbol: "exclamationmark.triangle.fill", matches: phase => phase.NeedsAttention);

    public static readonly UtilityFilter Yesterday = new("yesterday", "Yesterday", "calendar",
        (entry, calendar) => calendar.DaysAgo(entry.Date) == 1);
    public static readonly UtilityFilter Visits = new("visits", "History", "clock.arrow.circlepath", (entry, _) => entry.History is not null);
    public static readonly UtilityFilter Archived = new("archived", "Archive", "archivebox", (entry, _) => entry.ArchiveFilterGroup is not null);
    public static readonly UtilityFilter Files = new("files", "Downloads", "arrow.down.circle", (entry, _) => entry.DownloadPhase is not null);
    public static readonly UtilityFilter Once = new("once", "Visited Once", "clock", (entry, _) => entry.History?.VisitCount == 1);
    public static readonly UtilityFilter Repeated = new("repeated", "Repeated Visits", "clock", (entry, _) => entry.History?.VisitCount > 1);
    public static readonly UtilityFilter Frequent = new("frequent", "5+ Visits", "clock", (entry, _) => entry.History?.VisitCount >= 5);
    public static readonly UtilityFilter Failed = new("failed", "Failed", "exclamationmark.circle", (entry, _) => entry.DownloadPhase == DownloadPhase.Failed);
    public static readonly UtilityFilter Canceled = new("canceled", "Canceled", "xmark.circle", (entry, _) => entry.DownloadPhase == DownloadPhase.Canceled);

    internal static IReadOnlyList<UtilityFilter> Archive { get; } =
        [ArchiveClosed, ArchiveAutomatic, ArchiveSynced, ArchiveQuickWindow];

    internal static IReadOnlyList<UtilityFilter> Recent { get; } = [RecentToday, RecentPastWeek, RecentPastMonth];

    internal static IReadOnlyList<UtilityFilter> Downloads { get; } =
        [DownloadsInProgress, DownloadsFinished, DownloadsNeedsAttention];

    public static IReadOnlyList<UtilityFilter> All { get; } = [
        Everything,
        ArchiveClosed, ArchiveAutomatic, ArchiveSynced, ArchiveQuickWindow,
        RecentToday, RecentPastWeek, RecentPastMonth,
        DownloadsInProgress, DownloadsFinished, DownloadsNeedsAttention,
        Yesterday, Visits, Archived, Files, Once, Repeated, Frequent, Failed, Canceled
    ];

    #endregion

    #region Variables

    private readonly Func<UtilityEntry, UtilityCalendar, bool> passes;
    private readonly Func<UtilityEntry, UtilityCalendar, DateTimeOffset>? expiry;

    public string Name { get; }

    [Localized]
    public string Title { get; }

    /// The SF Symbol beside the filter's title.
    public string Symbol { get; }

    #endregion

    #region Constructors

    private UtilityFilter(string name, string title, string symbol, Func<UtilityEntry, UtilityCalendar, bool> passes,
        Func<UtilityEntry, UtilityCalendar, DateTimeOffset>? expiry = null) {
        Name = name;
        Title = title;
        Symbol = symbol;
        this.passes = passes;
        this.expiry = expiry;
    }

    #endregion

    #region Actions - Lookup

    public static UtilityFilter? Named(string? name) => All.FirstOrDefault(filter => filter.Name == name);

    #endregion

    #region Actions - Filtering

    /// Whether the list includes `entry` under `calendar`.
    internal bool Includes(UtilityEntry entry, UtilityCalendar calendar) => passes(entry, calendar);

    /// When `entry` grows too old for this filter, or null when age alone
    /// never takes it out, as for a filter midnight ends.
    internal DateTimeOffset? Expiry(UtilityEntry entry, UtilityCalendar calendar) => expiry?.Invoke(entry, calendar);

    private static UtilityFilter ForArchive(ArchiveFilterGroup group) => new(
        name: $"archive.{group.Name}",
        title: group.Title,
        symbol: group.Symbol,
        passes: (entry, _) => entry.ArchiveFilterGroup == group);

    private static UtilityFilter ForDownloadPhase(string name, string title, string symbol, Func<DownloadPhase, bool> matches) => new(
        name: name,
        title: title,
        symbol: symbol,
        passes: (entry, _) => entry.DownloadPhase is { } phase && matches(phase));

    #endregion

    #region Actions - Menus

    /// The row of `surface`'s filter menu in `scope`'s Space that shows only
    /// what this filter keeps, checked while it is `current`, the filter the
    /// list shows.
    internal MenuRow Row(MenuSpace scope, UtilitySurface surface, UtilityFilter current) => new MenuToggleRow(
        new MenuUtilityFilterTitle(this), new SymbolMenuIcon(Symbol),
        new UtilityFilterMenuChoice(scope.WorkspaceId, scope.Space.Id, surface, this), IsChecked: this == current);

    /// Asks the platform to show only what this filter keeps in `surface`'s
    /// list, while the surface offers it.
    internal void Run(UtilitySurface surface, MenuTurn turn) {
        if (surface.Filters.Contains(this)) turn.Request(new ChooseUtilityFilter(surface, this));
    }

    #endregion
}
