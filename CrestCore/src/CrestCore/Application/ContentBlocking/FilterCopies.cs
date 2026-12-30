using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

#region Types

/// One thing the library downloads: a catalog list or one the person added,
/// named on the device by `Name` and on the wire by `Id`.
internal sealed record FilterSource(string Name, Guid Id, string Url);

#endregion

/// The device's copy of every list and of the resources: which of them the
/// person's choices ask for, when each is due again, what is being downloaded
/// and how often a download failed. `gate` is the library's lock.
internal sealed class FilterCopies {
    #region Static Variables

    /// How the person's own filters are named among the lists' inputs.
    internal const string CustomFiltersName = "my-filters";
    /// What the names of the lists the person added start with on the device.
    private const string CustomPrefix = "custom-";

    /// The uBlock Origin release whose scriptlets and redirect resources the
    /// filter loads, as Crest publishes them for download, and how they are
    /// named on the device and on the wire.
    private const string ResourcesRelease = "ublock-resources-1.75.4";
    // ADR 0005: code run in pages comes only from this reviewed pin
    private const string ResourcesSHA256 = "e9cbfd34a2708f446a114dc17e8aba8e772541c0999b4a29950df0368fa3ad09";
    internal const string ResourcesName = "resources";
    internal static readonly Guid ResourcesId = IdNamed(ResourcesName);
    internal const string PublishedResourcesUrl =
        "https://github.com/crest-browser/Crest/releases/download/" + ResourcesRelease + "/ublock-resources.json";

    /// AdGuard's URL Tracking filter, in its build for uBlock Origin, and how
    /// it is named on the device and on the wire. The device keeps it while
    /// it cleans copied links, whatever level ad blocking blocks at, and reads
    /// only its `$removeparam` filters, beside Crest's own baseline: it never
    /// shows among the lists, nor reaches the content rules or the engine
    /// filter.
    internal const string LinkTrackingName = "link-tracking";
    internal static readonly Guid LinkTrackingId = IdNamed(LinkTrackingName);
    private const string LinkTrackingUrl = FilterList.AdGuard + "17.txt";

    private static readonly TimeSpan ShortestRefresh = TimeSpan.FromHours(12);
    private static readonly TimeSpan LongestRefresh = TimeSpan.FromDays(7);
    private static readonly TimeSpan UsualRefresh = TimeSpan.FromDays(4);
    private static readonly TimeSpan FirstRetry = TimeSpan.FromMinutes(30);
    private static readonly TimeSpan LongestRetry = TimeSpan.FromHours(12);
    /// The most times a failed download's retry wait doubles from the first.
    private const int MostRetryDoublings = 16;
    /// How much later than its refresh a copy is due at most, as a share of
    /// the refresh, so devices do not all ask at once.
    private const double RefreshSpread = 0.1;
    /// How long a download the core handed out keeps the list from being
    /// handed out again.
    private static readonly TimeSpan FetchLease = TimeSpan.FromMinutes(10);

    #endregion

    #region Variables

    private readonly Lock gate;
    private readonly FilterFolder folder;
    private readonly IReadOnlyList<string> languages;
    private readonly Func<FilterPreferences> preferences;
    private readonly IClock clock;
    /// Where the scriptlet and redirect resources come from, and the digest
    /// they must have.
    private readonly FilterSource resourcesSource;
    private readonly string resourcesDigest;
    private readonly FilterSource linkTrackingSource = new(LinkTrackingName, LinkTrackingId, LinkTrackingUrl);
    private readonly Dictionary<string, FilterCopy> copies = [];
    private readonly Dictionary<string, DateTimeOffset> leases = [];
    /// Whether the desktop host downloads the lists, rather than the interface.
    private bool takesNative;

    /// What the person chose for filtering now. Read outside the lock.
    internal FilterPreferences Chosen => preferences();

    /// The pinned resources, when the device holds them. Read under the lock,
    /// as every member below that answers an input is.
    internal FilterInput? PinnedResources =>
        DigestOf(ResourcesName) is { } digest && IsPinned(digest) ? new(ResourcesName, digest) : null;

    /// Whether a download handed out moments ago is still to report. The
    /// link-tracking list feeds no rules, so a download of it does not count.
    internal bool AwaitsDownloads {
        get {
            var now = clock.Now;
            return leases.Any(lease => lease.Key != LinkTrackingName && now - lease.Value < FetchLease);
        }
    }

    #endregion

    #region Constructors

    internal FilterCopies(Lock gate, FilterFolder folder, IReadOnlyList<string>? languages, Func<FilterPreferences> preferences,
        IClock clock, string? resourcesUrl, string? resourcesDigest) {
        this.gate = gate;
        this.folder = folder;
        this.languages = languages ?? [];
        this.preferences = preferences;
        this.clock = clock;
        resourcesSource = new(ResourcesName, ResourcesId, resourcesUrl ?? PublishedResourcesUrl);
        this.resourcesDigest = resourcesDigest ?? ResourcesSHA256;
        Restore();
    }

    #endregion

    #region Actions - Naming

    /// How a catalog list is named on the wire: the same on every device.
    internal static Guid IdOf(FilterList list) => IdNamed(list.Name);

    /// How the download named `name` on the device is named on the wire,
    /// made from that name, so it is the same on every device and no
    /// identity is written out.
    private static Guid IdNamed(string name) =>
        new(SHA256.HashData(Encoding.UTF8.GetBytes("crest.filter-list:" + name)).AsSpan(0, 16));

    /// How a list the person added is named on the device.
    internal static string NameOf(CustomFilterList list) => CustomPrefix + list.Id.ToString("N");

    internal static bool IsCatalog(string name) => FilterList.Named(name) is not null;

    internal static string Digest(string text) => Digest(Encoding.UTF8.GetBytes(text));

    private static string Digest(byte[] bytes) => Convert.ToHexStringLower(SHA256.HashData(bytes));

    internal bool IsPinned(string digest) => digest == resourcesDigest;

    #endregion

    #region Actions - Subscriptions

    /// Whether the device subscribes to `list`: as the person turned it, or as
    /// the level they chose turns it.
    internal bool IsOn(FilterList list, FilterPreferences chosen) =>
        chosen.Choices.TryGetValue(list, out bool isOn) ? isOn : list.IsOnByDefault(chosen.Level, languages);

    /// Whether the person turned any catalog list against their level.
    internal bool Customizes(FilterPreferences chosen) => chosen.Level.BlocksContent
        && FilterList.All.Any(list => IsOn(list, chosen) != list.IsOnByDefault(chosen.Level, languages));

    /// The lists the device subscribes to: the catalog's, then the person's.
    private IEnumerable<FilterSource> Lists(FilterPreferences chosen) =>
        FilterList.All.Where(list => IsOn(list, chosen)).Select(list => new FilterSource(list.Name, IdOf(list), list.Source))
            .Concat(chosen.CustomLists.Where(list => list.IsOn).Select(list => new FilterSource(NameOf(list), list.Id, list.Url)));

    /// Every download in force: the lists the device subscribes to, the
    /// resources, and the link-tracking list while the device cleans copied
    /// links.
    private IEnumerable<FilterSource> Downloads(FilterPreferences chosen) {
        var downloads = Lists(chosen).Append(resourcesSource);
        return chosen.CleansCopiedLinks ? downloads.Append(linkTrackingSource) : downloads;
    }

    #endregion

    #region Actions - Reading

    internal FilterCopy? Named(string name) => copies.GetValueOrDefault(name);

    internal string? DigestOf(string name) => Named(name)?.Digest;

    /// The lists in force that the device holds a copy of, and the person's
    /// own filters.
    internal List<FilterInput> Subscribed(FilterPreferences chosen) {
        var inputs = new List<FilterInput>();
        foreach (var source in Lists(chosen))
            if (DigestOf(source.Name) is { } digest) inputs.Add(new(source.Name, digest));
        if (chosen.CustomFilters.Length > 0) inputs.Add(new(CustomFiltersName, Digest(chosen.CustomFilters)));
        return inputs;
    }

    /// The catalog's lists in force whose copies the desktop host downloaded.
    internal List<FilterInput> NativeCatalog(FilterPreferences chosen) {
        var inputs = new List<FilterInput>();
        foreach (var source in Lists(chosen).Where(source => IsCatalog(source.Name)))
            if (Named(source.Name) is { Native: true, Digest: { } digest }) inputs.Add(new(source.Name, digest));
        return inputs;
    }

    #endregion

    #region Actions - Downloads

    /// The desktop host takes the downloads from now on.
    internal void TakeNative() => takesNative = true;

    /// The downloads due now, as `FilterLibrary.Due` hands them out to the
    /// lane, native or not, that takes them on this host.
    internal IReadOnlyList<FilterDownload> Due(bool native) {
        if (takesNative != native) return [];
        var chosen = preferences();
        var now = clock.Now;
        lock (gate) {
            var due = new List<FilterDownload>();
            foreach (var source in Downloads(chosen)) {
                copies.TryGetValue(source.Name, out var copy);
                // Resources other than the pinned ones, as an earlier release
                // pinned, are replaced at once.
                bool stale = source == resourcesSource && copy?.Digest is { } held && held != resourcesDigest
                    && copy.Failures == 0;
                // Do not send validators for a catalog copy the interface could have written.
                bool needsNative = native && IsCatalog(source.Name) && copy is { Native: false, Digest: not null };
                if (copy is not null && copy.DueAt > now && !stale && !(needsNative && copy.Failures == 0)) continue;
                if (leases.TryGetValue(source.Name, out var leased) && now - leased < FetchLease) continue;
                leases[source.Name] = now;
                bool holdsText = copy?.Digest is not null && !stale && !needsNative;
                due.Add(new(source.Id, source.Url, holdsText ? copy!.EntityTag : null, holdsText ? copy!.LastModified : null));
            }
            return due;
        }
    }

    /// Makes every download in force due now, as the person asked to update
    /// the lists, so the platform downloads each again on its next ask.
    /// Answers whether any was held.
    internal bool RefreshAll() {
        var chosen = preferences();
        var now = clock.Now;
        lock (gate) {
            bool any = false;
            foreach (var source in Downloads(chosen)) {
                leases.Remove(source.Name);
                if (!copies.TryGetValue(source.Name, out var copy) || copy.DueAt <= now) continue;
                copies[source.Name] = copy with { DueAt = now };
                any = true;
            }
            if (any) Save();
            return any;
        }
    }

    /// What `id` names among the downloads in force, or null for one the
    /// person turned off or removed since it was handed out.
    private FilterSource? SourceOf(Guid id, string? nativeAddress) {
        if (takesNative != (nativeAddress is not null)) return null;
        // A custom list ID can coincide with a catalog ID. Only the address
        // the updater actually used can credit the catalog copy.
        return Downloads(preferences()).FirstOrDefault(source => source.Id == id
            && (nativeAddress is null || source.Url == nativeAddress));
    }

    /// Keeps the copy a download of `id` brought. A copy the device cannot
    /// keep counts as a failed download. Answers whether the lists it feeds
    /// changed, or null when `id` names no download the core asked for. The
    /// caller holds no lock: the text is hashed, counted and written here.
    internal bool? Fetched(Guid id, string text, string? entityTag, string? lastModified, string? nativeAddress) {
        if (SourceOf(id, nativeAddress) is not { } source) return null;
        bool changed;
        try {
            var bytes = Encoding.UTF8.GetBytes(text);
            string digest = Digest(bytes);
            // Resources run in pages, so only the pinned bytes are kept.
            if (source == resourcesSource && digest != resourcesDigest) {
                Fail(source, tooLarge: false);
                return false;
            }
            var listText = new FilterListText(text);
            if (bytes.Length > FilterLibrary.MaximumListBytes || listText.RuleCount() > FilterLibrary.MaximumListRules) {
                Fail(source, tooLarge: true);
                return false;
            }
            var refresh = Refresh(listText.Expiry());
            string? title = listText.Title();
            var now = clock.Now;
            // Once the new text is written, nothing here fails for the device:
            // a state that cannot be saved stays in memory, so the copy is
            // kept and its rules are converted.
            lock (gate) {
                bool fromNative = nativeAddress is not null && IsCatalog(source.Name);
                changed = !copies.TryGetValue(source.Name, out var previous) || previous.Digest != digest
                    || previous.Native != fromNative;
                if (changed) folder.KeepText(source.Name, bytes, text);
                copies[source.Name] = new(digest, entityTag, lastModified, now, Next(now, refresh), refresh, 0, title,
                    Native: fromNative);
                leases.Remove(source.Name);
                Save();
            }
        } catch (Exception error) when (FilterFolder.IsDeviceFailure(error)) {
            // A download the device cannot write, or make room for, is not
            // kept: the copy it holds stays in force, and the list is tried
            // again later, as after a failed download.
            Fail(source, tooLarge: false);
            return false;
        }
        // The link-tracking list has no content rules to convert.
        return changed && source != linkTrackingSource;
    }

    /// The copy `id` names is still current. Answers whether the device holds it.
    internal bool NotModified(Guid id, string? nativeAddress) {
        if (SourceOf(id, nativeAddress) is not { } source) return false;
        var now = clock.Now;
        lock (gate) {
            if (!copies.TryGetValue(source.Name, out var copy) || copy.Digest is null
                || (nativeAddress is not null && IsCatalog(source.Name) && !copy.Native)) return false;
            copies[source.Name] = copy with { UpdatedAt = now, DueAt = Next(now, copy.Refresh), Failures = 0 };
            leases.Remove(source.Name);
            Save();
        }
        return true;
    }

    /// A download of `id` brought nothing the core can use. Answers whether
    /// `id` names a download the core asked for.
    internal bool Failed(Guid id, bool tooLarge, string? nativeAddress) {
        if (SourceOf(id, nativeAddress) is not { } source) return false;
        Fail(source, tooLarge);
        return true;
    }

    /// Keeps the copy the device holds after a download of `source` brought
    /// nothing it can use, too large or not at all, and tries again later.
    private void Fail(FilterSource source, bool tooLarge) {
        var now = clock.Now;
        lock (gate) {
            var copy = copies.GetValueOrDefault(source.Name) ?? new(null, null, null, null, now, UsualRefresh, 0);
            int failures = copy.Failures + 1;
            var retry = TimeSpan.FromTicks(Math.Min(LongestRetry.Ticks, FirstRetry.Ticks << Math.Min(failures - 1, MostRetryDoublings)));
            copies[source.Name] = copy with { DueAt = now + retry, Failures = failures, TooLarge = tooLarge || copy.TooLarge };
            leases.Remove(source.Name);
            Save();
        }
    }

    /// Forgets the copy of each list the person removed.
    internal void ForgetRemoved() {
        var kept = preferences().CustomLists.Select(NameOf).ToHashSet();
        lock (gate) {
            foreach (var gone in copies.Keys.Where(name => name.StartsWith(CustomPrefix, StringComparison.Ordinal) && !kept.Contains(name)).ToList()) {
                copies.Remove(gone);
                leases.Remove(gone);
                folder.RemoveText(gone);
            }
            Save();
        }
    }

    /// How long a copy stays current: what the list says, within the bounds
    /// that keep updates neither stale nor a burden on its maintainers.
    private static TimeSpan Refresh(TimeSpan? expiry) {
        var refresh = expiry ?? UsualRefresh;
        return refresh < ShortestRefresh ? ShortestRefresh : refresh > LongestRefresh ? LongestRefresh : refresh;
    }

    /// When a copy brought up to date `now` is due, spread over
    /// `RefreshSpread` of its refresh.
    private static DateTimeOffset Next(DateTimeOffset now, TimeSpan refresh) =>
        now + refresh + TimeSpan.FromTicks((long)(refresh.Ticks * RefreshSpread * Random.Shared.NextDouble()));

    #endregion

    #region Actions - Storage

    /// Keeps every copy's state. The caller holds the lock.
    private void Save() {
        var lists = new JsonObject();
        foreach (var (name, copy) in copies) lists[name] = copy.Encoded();
        folder.KeepCopyStates(lists);
    }

    /// Reads what a previous launch kept. A copy whose text is gone, or a
    /// state that does not read, starts the list over.
    private void Restore() {
        foreach (var (name, value) in folder.CopyStates() ?? []) {
            bool known = IsCatalog(name) || name is ResourcesName or LinkTrackingName || name.StartsWith(CustomPrefix, StringComparison.Ordinal);
            if (!known || value is not JsonObject state) continue;
            if (FilterCopy.DigestIn(state) is not null && !folder.HoldsText(name)) continue;
            copies[name] = FilterCopy.Decoded(state, UsualRefresh);
        }
    }

    #endregion
}
