using CrestCore.Application;

namespace CrestCore.Contracts;

/// A utility list a Space shows: its archive, its history, its downloads, or
/// its Library, which lists all three on one timeline. Each surface carries
/// its presentation, the filters it offers and how it collects its entries.
/// Matches the Mac's `BrowserUtilitySurface`. `All` is append-only, since a
/// surface travels as its index.
public sealed class UtilitySurface {
    #region Static Variables

    public static readonly UtilitySurface Archive = new(
        name: "archive",
        title: "Archive",
        symbol: "archivebox",
        searchPrompt: "Search Archive…",
        spaceSearchPromptFormat: "Search %@ Archive",
        libraryViewTitle: "Archive",
        libraryViewRank: 2,
        emptyTitle: "No Archived Tabs",
        emptyDescription: "Closed and automatically cleaned tabs from this Space appear here.",
        noResultsFormat: "No archived tabs in this Space match “%@”.",
        filterLabel: "Filter Archive",
        fields: [LibraryField.Website, LibraryField.Date, LibraryField.Title, LibraryField.Address, LibraryField.Reason],
        filters: [UtilityFilter.Everything, .. UtilityFilter.Archive],
        collect: context => UtilityEntry.FromArchive(context.Space));

    public static readonly UtilitySurface History = new(
        name: "history",
        title: "History",
        symbol: "clock.arrow.circlepath",
        searchPrompt: "Search History…",
        spaceSearchPromptFormat: "Search %@ History",
        libraryViewTitle: "History",
        libraryViewRank: 1,
        emptyTitle: "No History",
        emptyDescription: "Completed visits from this Space appear here and remain separate from every other Space.",
        noResultsFormat: "No history entries in this Space match “%@”.",
        filterLabel: "Filter History",
        fields: [LibraryField.Website, LibraryField.Date, LibraryField.Title, LibraryField.Address, LibraryField.Visits],
        filters: [UtilityFilter.Everything, .. UtilityFilter.Recent],
        collect: context => [.. context.Session.GroupHistory(context.Space).Select(UtilityEntry.FromHistory)],
        clearActionTitle: "Clear History",
        clearActionSymbol: "trash");

    public static readonly UtilitySurface Downloads = new(
        name: "downloads",
        title: "Downloads",
        symbol: "arrow.down.circle",
        searchPrompt: "Search Downloads…",
        spaceSearchPromptFormat: "Search %@ Downloads",
        libraryViewTitle: "Downloads",
        libraryViewRank: 3,
        emptyTitle: "No Downloads",
        emptyDescription: "Downloads from this Space appear here.",
        noResultsFormat: "No downloads in this Space match “%@”.",
        filterLabel: "Filter Downloads",
        fields: [LibraryField.Website, LibraryField.Date, LibraryField.Title, LibraryField.Status, LibraryField.FileType],
        filters: [UtilityFilter.Everything, .. UtilityFilter.Downloads],
        collect: context => [.. context.Downloads
            .Where(download => download.ProfileId == context.Space.ProfileId)
            .DistinctBy(download => download.Id)
            .Select(download => UtilityEntry.FromDownload(download, context.Platform))]);

    /// Everything the Space keeps on one timeline: its archive, its history
    /// and its downloads. A page closed into the archive is listed once, as
    /// the archived tab that brings it back, rather than again as a visit to
    /// the same address.
    public static readonly UtilitySurface Library = new(
        name: "library",
        title: "Library",
        symbol: "books.vertical",
        searchPrompt: "Search Library…",
        spaceSearchPromptFormat: "Search %@ Library",
        libraryViewTitle: "All",
        libraryViewRank: 0,
        emptyTitle: "Nothing Here Yet",
        emptyDescription: "Pages you visit, tabs you close and files you download in this Space appear here.",
        noResultsFormat: "Nothing in this Space matches “%@”.",
        filterLabel: "Filter Library",
        fields: LibraryField.All,
        filters: [UtilityFilter.Everything, .. UtilityFilter.Recent],
        collect: context => [.. Archive.Collect(context), .. History.Collect(context), .. Downloads.Collect(context)],
        clearActionTitle: "Clear History",
        clearActionSymbol: "trash",
        gathersLists: true);

    /// Every surface, in the order it travels.
    public static IReadOnlyList<UtilitySurface> All { get; } = [Archive, History, Downloads, Library];

    /// The lists the Library button's menu opens on their own, in its order.
    internal static IReadOnlyList<UtilitySurface> Lists { get; } = [.. All.Where(surface => !surface.GathersLists)];

    #endregion

    #region Variables

    private readonly Func<UtilityListContext, IReadOnlyList<UtilityEntry>> collect;

    public string Name { get; }

    [Localized]
    public string Title { get; }

    /// The SF Symbol for the surface.
    public string Symbol { get; }

    [Localized]
    public string SearchPrompt { get; }

    /// The prompt of a search that names the Space it searches beside that
    /// Space's crest, with `%@` standing for the Space's name.
    [Localized]
    public string SpaceSearchPromptFormat { get; }

    /// What the Library's view picker calls the surface: "All" for the
    /// Library itself, beside its lists.
    [Localized]
    public string LibraryViewTitle { get; }

    /// Where the Library's view picker offers the surface, the Library first
    /// and then its lists, as the Mac's `BrowserUtilitySurface.libraryViews`
    /// orders them.
    public int LibraryViewRank { get; }

    [Localized]
    public string EmptyTitle { get; }

    [Localized]
    public string EmptyDescription { get; }

    /// The no-results sentence with `%@` standing for the search text.
    [Localized]
    public string NoResultsFormat { get; }

    [Localized]
    public string FilterLabel { get; }

    /// The filters the surface's menu offers, `Everything` first.
    public IReadOnlyList<UtilityFilter> Filters { get; }

    /// The destructive action the filter menu appends, or null when it has none.
    [Localized]
    public string? ClearActionTitle { get; }

    /// The SF Symbol beside `ClearActionTitle`, or null when there is none.
    public string? ClearActionSymbol { get; }

    /// Whether the filter menu also offers to clear the Space's history.
    public bool ClearsHistory => ClearActionTitle is not null;

    /// Whether the surface gathers the Space's other lists onto one timeline,
    /// as the Library does, rather than being one of the lists the Library
    /// button's menu opens on its own.
    public bool GathersLists { get; }

    public IReadOnlyList<LibraryField> Fields { get; }

    #endregion

    #region Constructors

    private UtilitySurface(string name, string title, string symbol, string searchPrompt,
        string spaceSearchPromptFormat, string libraryViewTitle, int libraryViewRank, string emptyTitle,
        string emptyDescription, string noResultsFormat, string filterLabel, IReadOnlyList<UtilityFilter> filters,
        IReadOnlyList<LibraryField> fields, Func<UtilityListContext, IReadOnlyList<UtilityEntry>> collect, string? clearActionTitle = null,
        string? clearActionSymbol = null, bool gathersLists = false) {
        Name = name;
        Title = title;
        Symbol = symbol;
        SearchPrompt = searchPrompt;
        SpaceSearchPromptFormat = spaceSearchPromptFormat;
        LibraryViewTitle = libraryViewTitle;
        LibraryViewRank = libraryViewRank;
        EmptyTitle = emptyTitle;
        EmptyDescription = emptyDescription;
        NoResultsFormat = noResultsFormat;
        FilterLabel = filterLabel;
        Filters = filters;
        Fields = fields;
        ClearActionTitle = clearActionTitle;
        ClearActionSymbol = clearActionSymbol;
        GathersLists = gathersLists;
        this.collect = collect;
    }

    #endregion

    #region Actions - Lookup

    public static UtilitySurface? Named(string? name) => All.FirstOrDefault(surface => surface.Name == name);

    #endregion

    #region Actions - Presentation

    /// `filter` when this surface offers it, and otherwise `UtilityFilter.Everything`.
    public UtilityFilter NormalizeFilter(UtilityFilter? filter) =>
        filter is not null && Filters.Contains(filter) ? filter : UtilityFilter.Everything;

    internal bool Includes(UtilitySurface source) => GathersLists || this == source;

    /// The entries this surface lists from `context`, before search and filters.
    internal IReadOnlyList<UtilityEntry> Collect(UtilityListContext context) => collect(context);

    #endregion

    #region Actions - Menus

    /// The row of the Library button's menu in `scope`'s Space that opens
    /// this surface on its own, as the Mac's `BrowserSidebarLibraryButton`
    /// offers it.
    internal MenuRow LibraryMenuRow(MenuSpace scope) => new MenuActionRow(new MenuUtilitySurfaceTitle(this),
        new SymbolMenuIcon(Symbol), new LibraryListMenuChoice(scope.WorkspaceId, scope.Space.Id, this));

    /// Asks the platform to open this surface on its own.
    internal void Present(MenuTurn turn) => turn.Request(new PresentUtility(this));

    /// The destructive row this surface's filter menu appends in `scope`'s
    /// Space, or null where it appends none.
    internal MenuRow? ClearHistoryRow(MenuSpace scope) => ClearsHistory && ClearActionSymbol is { } symbol
        ? new MenuActionRow(new MenuUtilityClearTitle(this), new SymbolMenuIcon(symbol),
            new ClearHistoryMenuChoice(scope.WorkspaceId, scope.Space.Id, this), IsDestructive: true)
        : null;

    /// Asks the platform to confirm clearing the history of `scope`'s Space,
    /// where this surface's filter menu offers it.
    internal void ClearHistory(MenuSpace scope, MenuTurn turn) {
        if (ClearsHistory) turn.Request(new ConfirmClearHistory(scope.Space.Id));
    }

    #endregion
}
