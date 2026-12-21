using System.Runtime.CompilerServices;

using CrestCore.Contracts;

namespace CrestCore.Domain;

/// Everything one answer of a window's palette reads, captured once: the
/// Space the window shows and the tab it shows there, whether the window is
/// private and its default engine opens internal pages, the device's palette
/// preferences and search catalog, what the Space searches with and whether
/// it suggests searches, what the Space's palette remembers, the workspace's
/// other Spaces, and the time. Each kind of result reads it to find its rows,
/// and each signal to score them. It reads only immutable records, so a
/// palette answers without holding the core's lock.
internal sealed class PaletteContext {
    #region Static Variables

    /// Answers for the same immutable archive share its site icons. Replacing
    /// the archive starts a fresh index and lets the old one go with the list.
    private static readonly ConditionalWeakTable<IReadOnlyList<ArchivedTabState>, ILookup<string, (Guid Id, string Page)>>
        ArchiveIcons = [];

    #endregion

    #region Variables

    /// The Space the palette speaks for, or null when the window shows none
    /// the palette may read, as a locked one.
    public SpaceState? Space { get; }

    /// The tab the window shows, which the palette leaves out.
    public Guid? ShownTabId { get; }

    public bool IsPrivate { get; }
    public bool AllowsInternalPages { get; }
    public PalettePreferences Preferences { get; }
    public SearchCatalog Catalog { get; }

    /// What the Space searches with.
    public SearchProvider Search { get; }

    /// Whether the Space suggests searches as a person types.
    public bool Suggests { get; }

    /// Whether this path searches the command catalog's extra terms.
    internal bool SearchesCommandTerms { get; set; }

    public PaletteMemory Memory { get; }

    /// The workspace's other Spaces the palette may offer.
    public IReadOnlyList<SpaceState> Spaces { get; }

    public DateTimeOffset Now { get; }

    /// The Space's history by address, or null without a Space.
    public AddressIndex? History { get; }

    /// Cached per-tab palette lookup tables keyed by immutable `space.Tabs`.
    internal TabPaletteIndex? Tabs { get; }

    private (string Raw, string Folded)? foldedQuery;

    #endregion

    #region Constructors

    public PaletteContext(SpaceState? space, Guid? shownTabId, bool isPrivate, bool allowsInternalPages, PalettePreferences preferences,
        SearchCatalog catalog, PaletteMemory memory, IReadOnlyList<SpaceState> spaces, DateTimeOffset now) {
        Space = space;
        ShownTabId = shownTabId;
        IsPrivate = isPrivate;
        AllowsInternalPages = allowsInternalPages;
        Preferences = preferences;
        Catalog = catalog;
        Search = space is null ? catalog.DefaultFor(isPrivate) : catalog.For(space.Settings.BrowsingPreferences, isPrivate);
        Suggests = space is not null && catalog.SuggestsFor(space.Settings.BrowsingPreferences);
        Memory = memory;
        Spaces = spaces;
        Now = now;
        History = space is null ? null : AddressIndex.Of(space.History);
        Tabs = space is null ? null : TabPaletteIndex.Of(space.Tabs);
    }

    #endregion

    #region Actions - Evidence

    /// Scores the title, address and original page title before allocating a
    /// row. Returns null when none match. An empty query matches every place
    /// with zero text points.
    internal PlaceMatch? MatchPlace(PaletteQuery query, string title, string? url, string? pageTitle = null,
        string? precomputedPlace = null, bool hasPrecomputedPlace = false) {
        string? place = hasPrecomputedPlace ? precomputedPlace : (url is null ? null : PaletteMemory.Place(url));
        string address = place ?? "";
        bool prefixesTitle = query.Prefixes(title);
        bool prefixes = prefixesTitle || address.Length > 0 && query.Prefixes(address);
        int? score = query.IsEmpty ? 0 : query.Score(title, address);
        if (!query.IsEmpty && pageTitle is not null && query.Score(pageTitle, address) is { } page) score = Math.Max(score ?? 0, page);
        if (prefixes) score = Math.Max(score ?? 0, TextMatch.TextStart.Points);
        return score is { } matched ? new(matched, prefixes, prefixesTitle, place) : null;
    }

    /// Combines the text match with alternate names for open and saved tabs,
    /// visit history, tab activity and earlier palette choices.
    internal PaletteEvidence Evidence(PaletteQuery query, PaletteRow row, string title, string? url, PlaceMatch matched,
        DateTimeOffset? lastUsed = null, bool isOpen = false, bool isKept = false, HistoryEntryState? entry = null,
        string? pageTitle = null) {
        bool prefixesName = (isOpen || isKept)
            && (query.PrefixesSiteName(title) || pageTitle is not null && (query.Prefixes(pageTitle) || query.PrefixesSiteName(pageTitle)));
        entry ??= url is not null && new WebAddress(url).Normalized is { } normalized ? History?.Entry(normalized) : null;
        double frecency = url is null ? 0 : Memory.FrecencyForPlace(matched.Place, entry, Now);
        return new(matched.Score, matched.Prefixes, matched.PrefixesTitle, prefixesName, frecency, lastUsed, isOpen, isKept,
            Learned(query, row));
    }

    /// What ranking reads of a row that matched with `score` and is no
    /// place: only the match and what earlier picks add.
    public PaletteEvidence Matched(PaletteQuery query, PaletteRow row, int score) =>
        new(score, Prefixes: false, PrefixesTitle: query.Prefixes(row.Title), PrefixesName: false, Frecency: 0, LastUsed: null,
            IsOpen: false, IsKept: false, Learned(query, row));

    /// What the person's earlier picks for what was typed add to `row`.
    public double Learned(PaletteQuery query, PaletteRow row) {
        if (!Preferences.LearnsChoices || Memory.Choices.Count == 0 || Destination(row) is not { } destination) return 0;
        return Memory.LearnedFolded(FoldedQuery(query.Text), destination, Now);
    }

    private string FoldedQuery(string raw) {
        if (foldedQuery is { } cached && cached.Raw == raw) return cached.Folded;
        string folded = PaletteMemory.Folded(raw);
        foldedQuery = (raw, folded);
        return folded;
    }

    /// Where `row` leads, as picks remember it.
    public PaletteDestination? Destination(PaletteRow row) =>
        row.Kind.Destination(row, TabAddress);

    private string? TabAddress(Guid tabId) => Tabs?.TabAddress(tabId);

    #endregion

    #region Actions - Icons

    /// The tabs whose icon a row that opens `url` may wear, best first: the
    /// Space's tabs showing the same page, whatever their fragment, then the
    /// others on the same site, its host in lower case without `www.` with
    /// its port; among each, open tabs and the pins the Space shows before
    /// archived tabs. None for an address that names no web page.
    public IReadOnlyList<Guid> IconTabs(string url) {
        if (Space is not { } space || Tabs is not { } tabIndex
            || new WebAddress(url).Normalized is not { } page || Site(url) is not { } site) return [];
        var live = tabIndex.TabsForSite(site);
        var archived = space.ArchivedTabs.Count > 0 ? ArchiveIcons.GetValue(space.ArchivedTabs, ArchivedTabsBySite)[site] : [];
        if (live.Count == 0 && !archived.Any()) return [];
        List<Guid> samePage = [];
        List<Guid> sameSite = [];
        foreach (var tab in live) {
            if (tab.Page == page) samePage.Add(tab.Id);
            else sameSite.Add(tab.Id);
        }
        foreach (var tab in archived) {
            if (tab.Page == page) samePage.Add(tab.Id);
            else sameSite.Add(tab.Id);
        }
        if (sameSite.Count == 0) return samePage;
        if (samePage.Count == 0) return sameSite;
        samePage.AddRange(sameSite);
        return samePage;
    }

    private static ILookup<string, (Guid Id, string Page)> ArchivedTabsBySite(IReadOnlyList<ArchivedTabState> archive) {
        List<(string Site, Guid Id, string Page)> found = [];
        foreach (var archived in archive)
            if (archived.Tab.Url is { } url && new WebAddress(url).Normalized is { } page && Site(url) is { } site)
                found.Add((site, archived.Tab.Id, page));
        return found.ToLookup(entry => entry.Site, entry => (entry.Id, entry.Page));
    }

    /// The site `url` names, as rows match tabs by: its host in lower case
    /// without `www.`, with its port when it is not the scheme's own.
    internal static string? Site(string url) {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var parsed) || parsed.Host.Length == 0) return null;
        string host = PaletteMemory.WithoutWww(parsed.Host.ToLowerInvariant());
        return parsed.IsDefaultPort ? host : $"{host}:{parsed.Port}";
    }

    #endregion

    #region Actions - Support

    /// The host `url` names, or null for none.
    public static string? Host(string? url) =>
        url is not null && Uri.TryCreate(url, UriKind.Absolute, out var parsed) && parsed.Host.Length > 0 ? parsed.Host : null;

    #endregion
}

/// Cached per-tab lookups keyed by an immutable `SpaceState.Tabs` list so
/// repeated palette keystrokes reuse parsed tab URLs, completion candidates,
/// and site-icon maps without re-parsing every tab.
internal sealed class TabPaletteIndex {
    private static readonly ConditionalWeakTable<IReadOnlyList<TabState>, TabPaletteIndex> Indexes = [];

    private readonly IReadOnlyList<TabState> tabs;
    private string?[]? urlPlaces;
    private string?[]? savedOrUrlPlaces;
    private AddressCandidate[]? completionCandidates;
    private Dictionary<Guid, TabState>? tabsById;
    private Dictionary<string, List<(Guid Id, string Page)>>? tabsBySite;

    private TabPaletteIndex(IReadOnlyList<TabState> tabs) => this.tabs = tabs;

    public static TabPaletteIndex Of(IReadOnlyList<TabState> tabs) => Indexes.GetValue(tabs, static list => new TabPaletteIndex(list));

    public string? UrlPlace(int index) {
        if (urlPlaces is null) {
            var built = new string?[tabs.Count];
            for (int i = 0; i < tabs.Count; i++) built[i] = tabs[i].Url is { } url ? PaletteMemory.Place(url) : null;
            urlPlaces = built;
        }
        return urlPlaces[index];
    }

    public string? SavedOrUrlPlace(int index) {
        if (savedOrUrlPlaces is null) {
            var built = new string?[tabs.Count];
            for (int i = 0; i < tabs.Count; i++) {
                string? address = tabs[i].SavedAddress ?? tabs[i].Url;
                built[i] = address is null ? null : PaletteMemory.Place(address);
            }
            savedOrUrlPlaces = built;
        }
        return savedOrUrlPlaces[index];
    }

    public IReadOnlyList<AddressCandidate> CompletionCandidates() {
        if (completionCandidates is { } cached) return cached;
        List<AddressCandidate> built = [];
        for (int i = 0; i < tabs.Count; i++) {
            var tab = tabs[i];
            if (tab.IsStartPage) continue;
            int source = tab.Placement.IsDurable ? AddressCandidate.SavedTabSource : AddressCandidate.OpenTabSource;
            if (tab.Url is { } url && AddressCandidate.Of(url, source, tab.LastActivatedAt, visits: 0) is { } shown) built.Add(shown);
            if (tab.SavedAddress is { } saved
                && AddressCandidate.Of(saved, AddressCandidate.SavedTabSource, tab.LastActivatedAt, visits: 0) is { } kept)
                built.Add(kept);
        }
        return completionCandidates = [.. built];
    }

    public string? TabAddress(Guid tabId) {
        tabsById ??= tabs.ToDictionary(tab => tab.Id);
        return tabsById.TryGetValue(tabId, out var found) ? found.SavedAddress ?? found.Url : null;
    }

    public IReadOnlyList<(Guid Id, string Page)> TabsForSite(string site) {
        if (tabsBySite is null) {
            var map = new Dictionary<string, List<(Guid Id, string Page)>>(StringComparer.Ordinal);
            for (int i = 0; i < tabs.Count; i++) {
                var tab = tabs[i];
                if (tab.Url is not { } url || new WebAddress(url).Normalized is not { } page
                    || PaletteContext.Site(url) is not { } tabSite) continue;
                if (!map.TryGetValue(tabSite, out var list)) {
                    list = [];
                    map[tabSite] = list;
                }
                list.Add((tab.Id, page));
            }
            tabsBySite = map;
        }
        return tabsBySite.TryGetValue(site, out var found) ? found : [];
    }
}

/// Lightweight value result of matching a place before row construction.
internal readonly record struct PlaceMatch(int Score, bool Prefixes, bool PrefixesTitle, string? Place);

/// What ranking reads of one row: how well the text matched it, whether the
/// text starts its title or address, whether it starts another name an open
/// or kept tab goes by (the site name its title ends with, or its page's own
/// title behind a name the person gave it), how much its page was used, when
/// its tab was last used, whether it is open or kept, and what the person's
/// earlier picks for the same text add.
internal sealed record PaletteEvidence(int Match, bool Prefixes, bool PrefixesTitle, bool PrefixesName, double Frecency,
    DateTimeOffset? LastUsed, bool IsOpen, bool IsKept, double Learned);
