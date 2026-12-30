using CrestCore.Contracts;

namespace CrestCore.Domain;

/// The Space's newest history entries that match, ranked by how well they
/// match and how often and recently their page was visited. One that starts
/// with the text and was used enough may lead.
internal sealed class HistoryFinder : PaletteFinder {
    #region Static Variables

    /// The newest history entries a query ranks.
    public const int Scan = 1_500;

    #endregion

    #region Variables

    protected override IReadOnlyList<PaletteSignal> Signals => [PaletteSignal.Learned, PaletteSignal.Usage, PaletteSignal.Match];

    protected override bool MayLead => true;

    #endregion

    #region Actions - Finding

    internal override IEnumerable<PaletteCandidate> Find(PaletteContext context, PaletteSource source, PaletteQuery query,
        PaletteRankingInput question, bool narrowed) {
        if (context.Space is not { } space) yield break;
        var places = context.History?.ScanPlaces(Scan);
        int count = Math.Min(Scan, space.History.Count);
        for (int i = 0; i < count; i++) {
            var entry = space.History[i];
            string? place = places is not null && i < places.Count ? places[i] : PaletteMemory.Place(entry.Url);
            string title = entry.Title.Length > 0 ? entry.Title : PaletteContext.Host(entry.Url) ?? entry.Url;
            if (context.MatchPlace(query, title, entry.Url, precomputedPlace: place, hasPrecomputedPlace: true) is not { } matched)
                continue;
            var row = PaletteRow.Of(PaletteRowKind.History, title, entry.Url, subject: entry.Id, address: entry.Url);
            var evidence = context.Evidence(query, row, title, entry.Url, matched, entry: entry);
            yield return Scored(context, source, row, evidence, matched.Place, Matching(evidence));
        }
    }

    #endregion
}
