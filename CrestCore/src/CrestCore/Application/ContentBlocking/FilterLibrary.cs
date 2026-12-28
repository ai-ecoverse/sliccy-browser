using System.Text;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The device's filter lists: the copy of each one the core downloaded, when
/// each is due again, and the WebKit content rule lists compiled from the ones
/// the device subscribes to. The copies live as files in a `ContentFilter`
/// folder beside the session file, never in the session, its sync or its
/// recovery checkpoint; a core without a storage directory keeps them in
/// memory. Converting lists into content rules runs on a worker, never under
/// the app's lock, and announces `ContentRuleListsChanged` when the new rules
/// are ready. Until a list arrives, Crest's own baseline rules block. The
/// library also keeps the link-tracking list up to date, which only cleans
/// copied links.
internal sealed class FilterLibrary {
    #region Static Variables

    /// The longest list the core keeps, within the 16 MiB an intent may carry.
    public const int MaximumListBytes = 15 * 1024 * 1024;
    /// The most rules the core takes from one list; a list with more is
    /// refused, as one too large is.
    public const int MaximumListRules = 300_000;

    /// The `!#if` tokens that hold in WebKit's content rules: WebKit's own, and
    /// uBlock Origin's own syntax, which the engine reads.
    private static readonly string[] WebKitConditions = ["env_safari", "ext_ublock"];

    #endregion

    #region Variables

    /// The one lock that guards the copies and everything made from them, so
    /// what is made always matches one state of the lists.
    private readonly Lock gate = new();
    private readonly FilterFolder folder;
    private readonly FilterCopies copies;
    private readonly FilterWorkers workers;
    private readonly ContentRuleOutput contentRules;
    private readonly EngineFilterOutput engineFilter;
    private readonly ProtectedScriptletOutput protectedScriptlets;
    private readonly IReadOnlySet<string> engineConditions;
    private readonly Action<Change> announce;
    /// The link-tracking list's filters, with the digest of the copy they
    /// were read from, so each copy is read once.
    private (string Digest, ParameterFilterList Filters)? linkTracking;
    /// A list changed while other downloads were out: the lists convert once
    /// the last of them reports.
    private bool rebuildDeferred;

    #endregion

    #region Constructors

    /// The library for a core keeping its session in `storageDirectory`, or in
    /// memory without one. `languages` decide the regional lists that are on
    /// by default; `preferences` answers the person's own choices, the lists
    /// they added and their own filters. Tests may name resources of their own
    /// with their digest, `resourcesDigest`.
    public FilterLibrary(string? storageDirectory, DevicePlatform platform, IReadOnlyList<string>? languages,
        Func<FilterPreferences> preferences, Action<Change> announce, IClock clock, string? resourcesUrl = null,
        string? resourcesDigest = null) {
        ArgumentNullException.ThrowIfNull(platform);
        ArgumentNullException.ThrowIfNull(preferences);
        ArgumentNullException.ThrowIfNull(announce);
        ArgumentNullException.ThrowIfNull(clock);
        this.announce = announce;
        engineConditions = new HashSet<string>([.. platform.EngineConditions, .. platform.FilterConditions]);
        folder = new(storageDirectory);
        copies = new(gate, folder, languages, preferences, clock, resourcesUrl, resourcesDigest);
        workers = new(gate);
        contentRules = new(gate, copies, folder, workers, new HashSet<string>([.. WebKitConditions, .. platform.FilterConditions]), announce);
        engineFilter = new(gate, copies, folder, workers, engineConditions);
        protectedScriptlets = new(gate, copies, folder, workers, engineConditions);
    }

    #endregion

    #region Actions - Lists

    /// Ad blocking as the settings show it: the level, whether the person
    /// turned any catalog list against it, every list, and their own filters.
    public FilterLists States() {
        var chosen = copies.Chosen;
        lock (gate) {
            var catalog = FilterList.All.Select(list => copies.Named(list.Name) is { } copy
                ? new FilterListState(list, copies.IsOn(list, chosen), copy.UpdatedAt, copy.Failures > 0)
                : new FilterListState(list, copies.IsOn(list, chosen), null, false));
            var custom = chosen.CustomLists.Select(list => {
                var copy = copies.Named(FilterCopies.NameOf(list));
                return new CustomFilterListState(list, copy?.Title ?? new WebAddress(list.Url).HostTitle, copy?.UpdatedAt, copy?.Failures > 0,
                    copy?.TooLarge == true);
            });
            return new(chosen.Level, copies.Customizes(chosen), [.. catalog], [.. custom], chosen.CustomFilters);
        }
    }

    /// The downloads due now: each one in force whose copy is missing or due,
    /// unless one was handed out moments ago. Handing them out keeps them
    /// from being handed out again for a while.
    public IReadOnlyList<FilterDownload> Due() => copies.Due(native: false);

    public IReadOnlyList<FilterDownload> DueNative() => copies.Due(native: true);

    /// The desktop host claims the download lane before the interface starts.
    public void EnableNativeDownloads(bool protectsScriptlets) {
        lock (gate) {
            copies.TakeNative();
            protectedScriptlets.IsEnabled = protectsScriptlets;
        }
    }

    /// Makes every download in force due now, as the person asked to update
    /// the lists. Answers whether any was held.
    public bool RefreshAll() => copies.RefreshAll();

    /// Keeps the copy a download of `id` brought, due again when the list says
    /// it expires, and converts the lists again if its rules changed. A copy
    /// the device cannot keep counts as a failed download. Answers whether
    /// `id` names a download the core asked for. The caller holds no core
    /// lock: the text is hashed, counted and written here.
    public bool Fetched(Guid id, string text, string? entityTag, string? lastModified, string? nativeAddress = null) {
        ArgumentNullException.ThrowIfNull(text);
        return copies.Fetched(id, text, entityTag, lastModified, nativeAddress) is { } changed && Settle(changed);
    }

    /// The copy `id` names is still current, as its server said. Answers
    /// whether the device holds that copy.
    public bool NotModified(Guid id, string? nativeAddress = null) =>
        copies.NotModified(id, nativeAddress) && Settle(changed: false);

    /// A download of `id` failed: the copy the device holds stays in use, and
    /// it is tried again later, each time a little later than the last.
    /// Answers whether `id` names a download the core asked for.
    public bool Failed(Guid id, string? nativeAddress = null) =>
        copies.Failed(id, tooLarge: false, nativeAddress) && Settle(changed: false);

    /// A download of `id` grew past the most the core keeps, and the platform
    /// stopped it: the copy the device holds stays in use, and the list shows
    /// it is too large. Answers whether `id` names a download the core asked for.
    public bool TooLarge(Guid id, string? nativeAddress = null) =>
        copies.Failed(id, tooLarge: true, nativeAddress) && Settle(changed: false);

    /// The person turned a list on or off, added or removed one, or changed
    /// their own filters. A list they removed goes with its copy.
    public void SubscriptionsChanged() {
        copies.ForgetRemoved();
        Rebuild();
    }

    /// Converts the lists again once no download handed out moments ago is
    /// still to report, so a batch of downloads converts them once; `changed`
    /// says the report just taken changed a list. Answers true, as the report
    /// was one the core asked for.
    private bool Settle(bool changed) {
        lock (gate) {
            rebuildDeferred |= changed;
            if (!rebuildDeferred || copies.AwaitsDownloads) return true;
            rebuildDeferred = false;
        }
        Rebuild();
        return true;
    }

    /// Brings every output up to date with the lists.
    private void Rebuild() {
        contentRules.Rebuild();
        RebuildFilters();
    }

    private void RebuildFilters() {
        protectedScriptlets.Rebuild();
        engineFilter.Rebuild();
    }

    #endregion

    #region Actions - Content rules

    /// The content rule lists a page that blocks applies now. The first call
    /// finds the rules a previous launch converted, or starts converting.
    public ContentRuleListSet Rules() {
        if (!contentRules.Request()) Rebuild();
        return contentRules.Lists;
    }

    /// The source of the compiled list `identifier`, which the current or a
    /// recent set names. Throws `Rejected` for one the core no longer holds,
    /// or cannot read or make room for now, which the engine asks for again.
    public ContentRuleList Source(string identifier) {
        ArgumentNullException.ThrowIfNull(identifier);
        return folder.RuleList(identifier) is { } source
            ? new(identifier, source) : throw new Rejected(new ContentRuleListUnavailable(identifier));
    }

    #endregion

    #region Actions - Engine filter

    /// The address of the slot an engine that checks each request itself
    /// checks against with `crest_content_filter_slot_check`. The first ask
    /// makes it, with the compiled filter in it; the slot lives as long as the
    /// core.
    public nint SlotAddress() {
        nint address = engineFilter.SlotAddress();
        RebuildFilters();
        return address;
    }

    /// What a document at `url` hides beyond what its engine blocks: on the
    /// `first` ask, the site's hiding rules and procedural filters; on every
    /// ask, the generic rules for the `classes` and `ids` it shows, one rule
    /// per selector so a selector the engine cannot read costs only itself, and
    /// the `resources` the filter blocks, whose elements collapse. Nothing
    /// before the filter is compiled.
    public CosmeticFilters Cosmetics(string url, bool first, IReadOnlyList<string> classes, IReadOnlyList<string> ids,
        IReadOnlyList<PageResource> resources) {
        ArgumentNullException.ThrowIfNull(url);
        return engineFilter.Read(current => CosmeticsWith(current, url, first, classes, ids, resources));
    }

    private static CosmeticFilters CosmeticsWith(ContentFilter? current, string url, bool first, IReadOnlyList<string> classes,
        IReadOnlyList<string> ids, IReadOnlyList<PageResource> resources) {
        if (current is null) return new(true, "", [], []);
        var page = current.ResourcesFor(url);
        IEnumerable<string> site = first ? page.HideSelectors : [];
        var generic = page.GenericHide || classes.Count + ids.Count == 0 ? [] : current.HiddenSelectors(classes, ids, page.Exceptions);
        var style = new StringBuilder();
        foreach (var selector in site.Concat(generic).Distinct())
            style.Append(selector).Append("{display:none!important}\n");
        var collapse = resources.Where(resource => current.Blocks(new ContentFilter.Request(resource.Url, url, resource.Kind.RequestKind)))
            .Select(resource => resource.Url).Distinct();
        return new(true, style.ToString(), first ? page.ProceduralActions : [], [.. collapse]);
    }

    /// The scriptlets the filter runs in a page's own world at `url`, before
    /// the page's scripts, as one script; empty for none, or before the filter
    /// is compiled. uBlock's scriptlets share state through a
    /// `scriptletGlobals` object their runner declares, so the script declares
    /// it too, in a function of its own that keeps their names off the page.
    public string Scriptlets(string url, bool protectedPage = false) {
        ArgumentNullException.ThrowIfNull(url);
        CompiledFilterOutput filter = protectedPage ? protectedScriptlets : engineFilter;
        var script = filter.Read(current => current?.ResourcesFor(url).InjectedScript ?? "");
        return script.Length == 0 ? "" : $"(function () {{\nconst scriptletGlobals = {{}};\n{script}\n}})();\n";
    }

    #endregion

    #region Actions - Link tracking

    /// The `$removeparam` filters of the link-tracking list's latest copy,
    /// read once per copy, or null before one arrived. The first ask after a
    /// copy arrives reads it holding no lock.
    public ParameterFilterList? LinkTrackingFilters() {
        string digest;
        lock (gate) {
            if (copies.DigestOf(FilterCopies.LinkTrackingName) is not { } held) return null;
            if (linkTracking is { } read && read.Digest == held) return read.Filters;
            digest = held;
        }
        if (folder.Text(FilterCopies.LinkTrackingName) is not { } text) return null;
        var filters = ParameterFilterList.Read(new FilterListText(text).Resolved(engineConditions));
        // A copy that arrived meanwhile is read on the next ask.
        lock (gate) linkTracking = (digest, filters);
        return filters;
    }

    #endregion

    #region Actions - Lifetime

    /// Starts no worker from now on, waits for every one still converting,
    /// compiling or announcing so they keep and announce what they made, and
    /// then closes: a download reported or a list changed afterwards writes
    /// nothing, so once this returns no worker runs and nothing writes in the
    /// folder.
    public void Stop() {
        workers.Stop();
        lock (gate) folder.Close();
    }

    /// Announces `change` once the filters `engine`'s pages use are up to date
    /// with the person's choices: at once when they are, or when the workers
    /// bringing them up to date end. A worker that fails leaves the filters in
    /// force, and ends the wait too.
    public void AnnounceOnceUpdated(Change change, EngineKind engine) {
        ArgumentNullException.ThrowIfNull(change);
        ArgumentNullException.ThrowIfNull(engine);
        var announcement = AnnounceAsync(change, engine);
        workers.Add(announcement);
    }

    private async Task AnnounceAsync(Change change, EngineKind engine) {
        while (Updating(engine) is { } worker) await worker.ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing);
        announce(change);
    }

    /// A worker bringing the filters `engine`'s pages use up to date, or null
    /// when none is. One that has more to do starts the next before it ends.
    private Task? Updating(EngineKind engine) {
        lock (gate) {
            if (engine.AppliesContentRules && contentRules.Worker is { IsCompleted: false } converting) return converting;
            return engineFilter.Worker is { IsCompleted: false } compiling ? compiling : null;
        }
    }

    #endregion
}
