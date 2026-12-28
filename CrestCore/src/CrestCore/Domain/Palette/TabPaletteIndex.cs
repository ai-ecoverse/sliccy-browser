using System.Runtime.CompilerServices;

using CrestCore.Contracts;

namespace CrestCore.Domain;

/// Cached per-tab lookups keyed by an immutable `SpaceState.Tabs` list so
/// repeated palette keystrokes reuse parsed tab URLs, completion candidates,
/// and site-icon maps without re-parsing every tab.
internal sealed class TabPaletteIndex {
    #region Static Variables

    private static readonly ConditionalWeakTable<IReadOnlyList<TabState>, TabPaletteIndex> Indexes = [];

    #endregion

    #region Variables

    private readonly IReadOnlyList<TabState> tabs;
    private string?[]? urlPlaces;
    private string?[]? savedOrUrlPlaces;
    private AddressCandidate[]? completionCandidates;
    private Dictionary<Guid, TabState>? tabsById;
    private ILookup<string, (Guid Id, string Page)>? tabsBySite;

    #endregion

    #region Constructors

    private TabPaletteIndex(IReadOnlyList<TabState> tabs) => this.tabs = tabs;

    #endregion

    #region Actions - Access

    public static TabPaletteIndex Of(IReadOnlyList<TabState> tabs) => Indexes.GetValue(tabs, static list => new TabPaletteIndex(list));

    #endregion

    #region Actions - Places

    public string? UrlPlace(int index) => (urlPlaces ??= Places(tab => tab.Url))[index];

    public string? SavedOrUrlPlace(int index) => (savedOrUrlPlaces ??= Places(tab => tab.SavedAddress ?? tab.Url))[index];

    /// The place of the address `address` reads from each tab, in the tabs' order.
    private string?[] Places(Func<TabState, string?> address) =>
        [.. tabs.Select(tab => address(tab) is { } url ? PaletteMemory.Place(url) : null)];

    public string? TabAddress(Guid tabId) {
        tabsById ??= tabs.ToDictionary(tab => tab.Id);
        return tabsById.TryGetValue(tabId, out var found) ? found.SavedAddress ?? found.Url : null;
    }

    #endregion

    #region Actions - Completion

    public IReadOnlyList<AddressCandidate> CompletionCandidates() {
        if (completionCandidates is { } cached) return cached;
        List<AddressCandidate> built = [];
        foreach (var tab in tabs) {
            if (tab.IsStartPage) continue;
            int source = tab.Placement.IsDurable ? AddressCandidate.SavedTabSource : AddressCandidate.OpenTabSource;
            if (tab.Url is { } url && AddressCandidate.Of(url, source, tab.LastActivatedAt, visits: 0) is { } shown) built.Add(shown);
            if (tab.SavedAddress is { } saved
                && AddressCandidate.Of(saved, AddressCandidate.SavedTabSource, tab.LastActivatedAt, visits: 0) is { } kept)
                built.Add(kept);
        }
        return completionCandidates = [.. built];
    }

    #endregion

    #region Actions - Sites

    public IEnumerable<(Guid Id, string Page)> TabsForSite(string site) => (tabsBySite ??= BySite(tabs))[site];

    /// The tabs of `tabs` that show a web page, by the site `PaletteContext.Site`
    /// names, each with its page's address without a fragment.
    internal static ILookup<string, (Guid Id, string Page)> BySite(IEnumerable<TabState> tabs) {
        List<(string Site, Guid Id, string Page)> found = [];
        foreach (var tab in tabs)
            if (tab.Url is { } url && new WebAddress(url).Normalized is { } page && PaletteContext.Site(url) is { } site)
                found.Add((site, tab.Id, page));
        return found.ToLookup(entry => entry.Site, entry => (entry.Id, entry.Page));
    }

    #endregion
}
