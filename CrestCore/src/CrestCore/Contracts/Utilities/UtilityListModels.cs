namespace CrestCore.Contracts;

#region Rows

/// One row of a utility list, `Id` naming what it lists and `Date` when it
/// happened: an archived tab, a history visit or a download, each a case of
/// its own, which the Library lists side by side. Matches the Mac's
/// `BrowserUtilityListItem`, which `BrowserUtilityListRow` draws.
[ContractUnion(HasVisitor = true)]
public abstract record UtilityListRow(Guid Id, DateTimeOffset Date);

/// What an Archive row can restore together, before searching or filtering.
public sealed record SyncedTabRestore(Guid EventId, Guid TabId, int Count) {
    #region Actions - Reading

    /// How many tabs of `space`'s archive each incoming merge closed.
    internal static IReadOnlyDictionary<Guid, int> Counts(SpaceState space) =>
        space.ArchivedTabs.Where(entry => entry.Closure is not null).CountBy(entry => entry.Closure!.EventId).ToDictionary();

    /// What the row of `entry` restores together, or null for a tab closed on
    /// its own. `counts` is its archive's `Counts`.
    internal static SyncedTabRestore? Of(ArchivedTabState entry, IReadOnlyDictionary<Guid, int> counts) =>
        entry.Closure is { } closure && counts[closure.EventId] is > 1 and var count ? new(closure.EventId, entry.Tab.Id, count) : null;

    #endregion
}

/// An archived tab in the Archive list or the Library, which restores the
/// tab: its title, why it was archived and from where, in the reason's symbol
/// and tone. As a Library tile it says why and at what time
/// (`TileSubtitle`), as the Mac's `BrowserUtilityGridTile` does.
public sealed record ArchiveUtilityRow(
    Guid Id,
    DateTimeOffset Date,
    string Title,
    UtilityText Subtitle,
    string SubtitleSymbol,
    StatusTone? SubtitleTone,
    UtilityText AccessibilityLabel,
    string TrailingSymbol,
    ArchivedTabState ArchivedTab,
    SyncedTabRestore? RestoreGroup,
    UtilityText TileSubtitle,
    IReadOnlyList<LibraryRecord> Visits,
    HistoryEntryState? History = null) : UtilityListRow(Id, Date);

/// A visit in the History list or the Library, which opens its page in a new
/// tab: its title, and its host with how often it was visited. As a Library
/// tile it names its host and the time of the visit (`TileSubtitle`).
public sealed record HistoryUtilityRow(
    Guid Id,
    DateTimeOffset Date,
    string Title,
    UtilityText Subtitle,
    UtilityText AccessibilityLabel,
    string TrailingSymbol,
    HistoryEntryState HistoryEntry,
    UtilityText TileSubtitle) : UtilityListRow(Id, Date);

/// A download in the Downloads list or the Library, as its presentation
/// shows it.
public sealed record DownloadUtilityRow(Guid Id, DateTimeOffset Date, DownloadRowPresentation Presentation)
    : UtilityListRow(Id, Date);

#endregion

#region Answers

/// One time-grouped section of rows in a utility list, under its running
/// head `Title` with `Caption`, its date, set beside it.
public sealed record UtilityListSection(
    string Id,
    UtilityTimeSection TimeSection,
    UtilityText Title,
    UtilityText Caption,
    DateTimeOffset SortDate,
    IReadOnlyList<UtilityListRow> Rows);

/// The core's answer for a Space's utility list on `Surface` under the
/// normalized `Filter`: the rows it lists in sections, or what it says when it
/// lists none. `RefreshesAt` is the next moment the answer changes with time
/// alone, the next local midnight or a row growing too old for the filter,
/// for the platform to ask again then; it is null when the list holds
/// nothing that grows older.
[ContractUnion(HasVisitor = true)]
public abstract record UtilityListAnswer(UtilitySurface Surface, UtilityFilter Filter, DateTimeOffset? RefreshesAt);

/// The rows a utility list shows, grouped by when, newest first.
public sealed record UtilityListSections(
    UtilitySurface Surface,
    UtilityFilter Filter,
    DateTimeOffset? RefreshesAt,
    IReadOnlyList<UtilityListSection> Sections,
    LibrarySelection Selection,
    IReadOnlyList<string> Websites) : UtilityListAnswer(Surface, Filter, RefreshesAt);

/// What a utility list shows when nothing matches: the symbol, title and
/// description for a search that matches nothing, a filter that leaves
/// nothing, or a surface with nothing to list. Matches the Mac's
/// `BrowserUtilityListEmptyPresentation`.
public sealed record UtilityListEmpty(
    UtilitySurface Surface,
    UtilityFilter Filter,
    DateTimeOffset? RefreshesAt,
    string Symbol,
    UtilityText Title,
    UtilityText Description,
    IReadOnlyList<string> Websites) : UtilityListAnswer(Surface, Filter, RefreshesAt);

#endregion
