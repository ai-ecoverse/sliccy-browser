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
        // A set of lists runs to tens of megabytes as rules, more than a phone
        // can hold several times over, so the texts and the rules stay in
        // UTF-8, and each compiled list goes straight to its file.
        var texts = new List<byte[]> { Encoding.UTF8.GetBytes(BaselineRules) };
        byte[]? own = null;
        foreach (var (name, _) in inputs) {
            if (RulesOf(name, customFilters) is not { } rulesText) continue;
            var text = Encoding.UTF8.GetBytes(rulesText);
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
        foreach (var part in Split(rules)) {
            identifiers.Add(Identifier(key, identifiers.Count));
            Folder.KeepRuleList(identifiers[^1], file => Write(part.Concat(rules.Exceptions), file));
        }
        return (key, new(identifiers));
    }

    /// Whether a converted rule hides elements rather than blocking a load.
    private static bool Hides(ReadOnlyMemory<byte> rule) => rule.Span.IndexOf("\"css-display-none\""u8) >= 0;

    /// The rules of each compiled list for `rules`: as many as fit beside every
    /// exception, which follow them in each list, since an exception reaches
    /// only the rules before it in its own list.
    private static IEnumerable<IReadOnlyList<ReadOnlyMemory<byte>>> Split(ContentFilter.ContentRules rules) {
        int room = RulesPerList - rules.Exceptions.Count;
        if (room <= 0) throw new InvalidOperationException("The lists hold more exceptions than one compiled list can.");
        return rules.Rules.Chunk(room);
    }

    /// Writes `rules` to `file` as the JSON array WebKit compiles.
    private static void Write(IEnumerable<ReadOnlyMemory<byte>> rules, Stream file) {
        file.WriteByte((byte)'[');
        bool isFirst = true;
        foreach (var rule in rules) {
            if (!isFirst) file.WriteByte((byte)',');
            isFirst = false;
            file.Write(rule.Span);
        }
        file.WriteByte((byte)']');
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
