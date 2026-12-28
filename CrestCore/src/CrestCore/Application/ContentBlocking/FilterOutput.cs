using System.Runtime;
using System.Security.Cryptography;
using System.Text;

using CrestCore.Domain;

namespace CrestCore.Application;

/// One text a filter is made from: a list's name, or how the person's own
/// filters are named among them, and the digest of what it says.
internal readonly record struct FilterInput(string Name, string Digest);

/// One thing made from the lists in force: its inputs name a key, a worker
/// makes it, and it is put in force if those inputs are still wanted, or made
/// again if they changed meanwhile. A failure leaves what is in force. `gate`
/// is the library's lock, which guards every output and the copies together.
internal abstract class FilterOutput<TMade>(Lock gate, FilterCopies copies, FilterFolder folder, FilterWorkers workers,
    IReadOnlySet<string> conditions) where TMade : class {
    #region Static Variables

    /// Names the converter: change it whenever the content filter's crate
    /// changes what lists convert to, so devices convert theirs again. The
    /// keys also hold the baseline rules' digest, so changing those does too.
    private const string Revision = "adblock-0.13.5+css-validation;own-hiding-only;trusted-chosen";

    /// Crest's own rules: third-party loads from well-known advertising and
    /// analytics hosts, which block before any list arrives and beside them,
    /// and video players that leave their place in the page to float over it
    /// as the reader scrolls on.
    protected const string BaselineRules = """
        ! Title: Crest baseline
        ##.jw-flag-floating .jw-wrapper
        ||doubleclick.net^$third-party
        ||googleadservices.com^$third-party
        ||googlesyndication.com^$third-party
        ||google-analytics.com^$third-party
        ||googletagmanager.com^$third-party
        ||ads-twitter.com^$third-party
        ||analytics.twitter.com^$third-party
        ||scorecardresearch.com^$third-party
        ||quantserve.com^$third-party
        ||hotjar.com^$third-party
        ||segment.io^$third-party
        ||segment.com^$third-party
        ||mixpanel.com^$third-party
        ||amplitude.com^$third-party
        ||clarity.ms^$third-party
        ||nr-data.net^$third-party
        ||taboola.com^$third-party
        ||outbrain.com^$third-party
        ||snap.licdn.com^$third-party
        """;

    private static readonly string BaselineDigest = FilterCopies.Digest(BaselineRules);

    #endregion

    #region Variables

    protected Lock Gate => gate;
    protected FilterCopies Copies => copies;
    protected FilterFolder Folder => folder;

    /// What is in force, and the key of the inputs it was made from; null
    /// before anything is.
    protected TMade? InForce { get; private set; }
    protected string? Key { get; private set; }

    /// The newest of the workers that make it.
    internal Task? Worker { get; private set; }

    /// The inputs being made, and whether it was asked for again meanwhile.
    private string? makingKey;
    private bool remakeWanted;

    #endregion

    #region Abstract Methods

    /// What it is made from for `chosen`, or null while nothing needs it. The
    /// caller holds the lock.
    protected abstract IReadOnlyList<FilterInput>? Inputs(FilterPreferences chosen);

    /// Makes it from `inputs`, with the key of those it could use. The caller
    /// holds no lock.
    protected abstract (string Key, TMade? Made) Make(string key, IReadOnlyList<FilterInput> inputs, string customFilters);

    #endregion

    #region Actions - Making

    /// Makes it again unless what is in force matches the lists: at once from
    /// what an earlier launch stored, or on a worker. A stopped library makes
    /// nothing.
    internal void Rebuild() {
        var chosen = copies.Chosen;
        TMade? restored;
        lock (gate) {
            if (workers.HasStopped) return;
            var inputs = Inputs(chosen);
            string? key = inputs is null ? null : KeyOf(inputs);
            if (key == Key) return;
            Expire();
            if (inputs is null || key is null) return;
            restored = Restored(key);
            if (restored is not null) {
                PutInForce(key, restored);
            } else if (makingKey is not null) {
                remakeWanted = true;
                return;
            } else {
                makingKey = key;
                Worker = workers.Start(() => Remake(key, inputs, chosen.CustomFilters));
                return;
            }
        }
        Announce(restored);
    }

    private void Remake(string key, IReadOnlyList<FilterInput> inputs, string customFilters) {
        TMade? made = null;
        bool again;
        try {
            (key, made) = Make(key, inputs, customFilters);
        } catch (Exception error) when (error is InvalidOperationException or DllNotFoundException or EntryPointNotFoundException
            || FilterFolder.IsDeviceFailure(error)) {
            // What is in force stays. The next change makes it again, as does
            // the next ask while nothing is in force.
        } finally {
            var chosen = copies.Chosen;
            lock (gate) {
                makingKey = null;
                again = remakeWanted;
                remakeWanted = false;
                // What was made for lists no longer wanted is not put in
                // force; the wanted one is made, or restored, next.
                if (made is not null && IsWanted(key, chosen)) {
                    PutInForce(key, made);
                    Keep(key, made);
                } else if (made is not null) {
                    Discard(made);
                    made = null;
                    again = true;
                }
            }
        }
        if (made is not null) Announce(made);
        if (again) Rebuild();
        else ReclaimCompilationMemory();
    }

    /// Schedules background Gen-2 collection after filter compilation without
    /// blocking main-thread FFI queries behind a stop-the-world pause.
    private static void ReclaimCompilationMemory() {
        GCSettings.LargeObjectHeapCompactionMode = GCLargeObjectHeapCompactionMode.CompactOnce;
        GC.Collect(2, GCCollectionMode.Forced, blocking: false);
    }

    /// Whether what was made for `key` is what `chosen` asks for now. The
    /// caller holds the lock.
    protected virtual bool IsWanted(string key, FilterPreferences chosen) => Inputs(chosen) is { } inputs && key == KeyOf(inputs);

    /// The key of what `inputs` make: it changes with any list's text, with
    /// the converter and with the conditions.
    protected string KeyOf(IReadOnlyList<FilterInput> inputs) {
        var description = new StringBuilder(KeyPrefix).Append(Revision).Append(':').Append(BaselineDigest).Append('\n');
        description.AppendJoin(',', conditions.Order(StringComparer.Ordinal)).Append('\n');
        foreach (var (name, digest) in inputs) description.Append(name).Append(':').Append(digest).Append('\n');
        return Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(description.ToString())));
    }

    /// What sets its keys apart from those of an output with the same inputs.
    protected virtual string KeyPrefix => "";

    /// The rules of the input `name` that hold on this engine, or null when
    /// its text is gone.
    protected string? RulesOf(string name, string customFilters) =>
        (name == FilterCopies.CustomFiltersName ? customFilters : folder.Text(name)) is { } text ? Resolved(text) : null;

    protected string Resolved(string text) => new FilterListText(text).Resolved(conditions);

    #endregion

    #region Actions - Putting in force

    /// Puts what was made for `key` in force. The caller holds the lock.
    protected virtual void PutInForce(string key, TMade made) {
        InForce = made;
        Key = key;
    }

    /// What is in force no longer matches the lists. It stays until its
    /// successor is ready. The caller holds the lock.
    protected virtual void Expire() { }

    /// Takes what is in force out of it. The caller holds the lock.
    protected void Clear() {
        InForce = null;
        Key = null;
    }

    /// What an earlier launch stored for `key` that can be put in force at
    /// once, or null. The caller holds the lock.
    protected virtual TMade? Restored(string key) => null;

    /// Stores that `made` is what `key` makes. The caller holds the lock.
    protected virtual void Keep(string key, TMade made) { }

    protected virtual void Discard(TMade made) { }

    /// Says that `made` was put in force. The caller holds no lock.
    protected virtual void Announce(TMade made) { }

    #endregion
}
