using System.Text;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The WebKit content rule lists converted from the lists in force, in the
/// folder from one launch to the next. Nothing converts until a WebKit engine
/// asks, so platforms running Chromium alone convert none.
internal sealed class ContentRuleOutput(Lock gate, FilterCopies copies, FilterFolder folder, FilterWorkers workers,
    IReadOnlySet<string> conditions, Action<Change> announce)
    : FilterOutput<ContentRuleListSet>(gate, copies, folder, workers, conditions) {
    #region Static Variables

    /// The most rules one compiled list holds; WebKit refuses more than 150,000.
    private const int RulesPerList = 70_000;

    private const string IdentifierPrefix = "com.pauldavis.crest.content-filter.";

    private static readonly ContentRuleListSet None = new([]);

    #endregion

    #region Variables

    private bool isRequested;

    /// The names stored for the set in force before this one, whose rules the
    /// device keeps for a switch back.
    private IReadOnlySet<string> previous = new HashSet<string>();

    internal ContentRuleListSet Lists {
        get {
            lock (Gate) return InForce ?? None;
        }
    }

    #endregion

    #region Actions - Asking

    /// Notes that an engine asked for the rules, and answers whether any are
    /// in force.
    internal bool Request() {
        lock (Gate) {
            isRequested = true;
            return Key is not null;
        }
    }

    #endregion

    #region Actions - Making

    protected override IReadOnlyList<FilterInput>? Inputs(FilterPreferences chosen) => isRequested ? Copies.Subscribed(chosen) : null;

    protected override (string Key, ContentRuleListSet? Made) Make(string key, IReadOnlyList<FilterInput> inputs, string customFilters) {
        var texts = new List<string> { BaselineRules };
        string? own = null;
        foreach (var (name, _) in inputs) {
            if (RulesOf(name, customFilters) is not { } text) continue;
            texts.Add(text);
            if (name == FilterCopies.CustomFiltersName) own = text;
        }
        var rules = ContentFilter.ContentRulesFor(texts);
        // The lists' hiding goes through the cosmetic bridge on every
        // engine: the generic rules as elements appear, and the sites' own
        // from its first answer. In the lists, a site's hiding rule matches
        // every address and is weighed on every load the page makes. The
        // person's own hiding, which Block Element writes, stays here: few
        // rules, which WebKit applies before a page first renders and in a
        // sheet the page can neither reach nor outrank.
        var ownHiding = own is null ? [] : ContentFilter.ContentRulesFor([own]).Rules.Where(Hides);
        rules = rules with { Rules = [.. rules.Rules.Where(rule => !Hides(rule)).Concat(ownHiding)] };
        var identifiers = new List<string>();
        foreach (var source in Split(rules)) {
            identifiers.Add(Identifier(key, identifiers.Count));
            Folder.KeepRuleList(identifiers[^1], source);
        }
        return (key, new(identifiers));
    }

    /// Whether a converted rule hides elements rather than blocking a load.
    private static bool Hides(string rule) => rule.Contains("\"css-display-none\"", StringComparison.Ordinal);

    /// The compiled lists for `rules`: as many rules as fit beside every
    /// exception, the exceptions after them in each list, since an exception
    /// reaches only the rules before it in its own list.
    private static IEnumerable<string> Split(ContentFilter.ContentRules rules) {
        int room = RulesPerList - rules.Exceptions.Count;
        if (room <= 0) throw new InvalidOperationException("The lists hold more exceptions than one compiled list can.");
        string exceptions = string.Join(',', rules.Exceptions);
        int total = rules.Rules.Count;
        for (int start = 0; start < total; start += room) {
            int end = Math.Min(start + room, total);
            int estimated = exceptions.Length + (end - start) * 96 + 4;
            var source = new StringBuilder(estimated).Append('[');
            for (int index = start; index < end; index++) {
                if (index > start) source.Append(',');
                source.Append(rules.Rules[index]);
            }
            if (exceptions.Length > 0) source.Append(',').Append(exceptions);
            yield return source.Append(']').ToString();
        }
    }

    private static string Identifier(string key, int index) => $"{IdentifierPrefix}{key[..16]}.{index}";

    #endregion

    #region Actions - Putting in force

    /// Rules neither this set nor the one before it names are never asked for
    /// again. The one before stays, so switching back, as between Balanced and
    /// Strict, restores it at once.
    protected override void PutInForce(string key, ContentRuleListSet made) {
        if (Key is { } before && before != key && InForce is { } set) previous = NamesStored(before, set);
        base.PutInForce(key, made);
        Folder.KeepOnlyRules(NamesStored(key, made), previous);
    }

    private static HashSet<string> NamesStored(string key, ContentRuleListSet set) => [key, .. set.Identifiers];

    protected override ContentRuleListSet? Restored(string key) =>
        Folder.StoredRuleLists(key, Identifier) is { } identifiers ? new(identifiers) : null;

    protected override void Keep(string key, ContentRuleListSet made) => Folder.KeepRuleListCount(key, made.Identifiers.Count);

    protected override void Announce(ContentRuleListSet made) => announce(new ContentRuleListsChanged(made));

    #endregion
}
