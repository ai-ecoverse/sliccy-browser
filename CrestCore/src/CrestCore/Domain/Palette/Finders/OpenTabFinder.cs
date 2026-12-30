using CrestCore.Contracts;

namespace CrestCore.Domain;

/// The Space's open tabs that match, other than the one the window shows,
/// ranked with exact displayed titles first, then by how well they match,
/// how often their page and how recently the tab was used, and whether the
/// person prefers open tabs. A tab can match by name or, for a tab the person
/// renamed, by its page's own title too. A strong prefix match may lead.
internal sealed class OpenTabFinder : PaletteFinder {
    #region Variables

    protected override IReadOnlyList<PaletteSignal> Signals =>
        [PaletteSignal.Learned, PaletteSignal.Recency, PaletteSignal.Usage, PaletteSignal.OpenTab, PaletteSignal.Match];

    protected override bool MayLead => true;

    #endregion

    #region Actions - Finding

    internal override IEnumerable<PaletteCandidate> Find(PaletteContext context, PaletteSource source, PaletteQuery query,
        PaletteRankingInput question, bool narrowed) {
        if (context.Space is not { } space) yield break;
        var tabs = context.Tabs;
        for (int i = 0; i < space.Tabs.Count; i++) {
            var tab = space.Tabs[i];
            if (tab.Id == context.ShownTabId || tab.IsStartPage || tab.Placement.IsDurable) continue;
            string? pageTitle = tab.DisplayTitle == tab.Title ? null : tab.Title;
            if (context.MatchPlace(query, tab.DisplayTitle, tab.Url, pageTitle,
                precomputedPlace: tabs?.UrlPlace(i), hasPrecomputedPlace: tabs is not null) is not { } matched)
                continue;
            var row = PaletteRow.Of(PaletteRowKind.Tab, tab.DisplayTitle, PaletteContext.Host(tab.Url) ?? tab.Url ?? "", tab: tab.Id);
            var evidence = context.Evidence(query, row, tab.DisplayTitle, tab.Url, matched, tab.LastActivatedAt, isOpen: true,
                pageTitle: pageTitle);
            var candidate = Scored(context, source, row, evidence, matched.Place, Matching(evidence));
            yield return matched.PrefixesTitle && query.MatchesExactly(tab.DisplayTitle)
                ? candidate with { HasExactTabTitle = true } : candidate;
        }
    }

    #endregion
}
