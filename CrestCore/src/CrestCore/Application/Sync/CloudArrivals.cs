using CrestCore.Contracts;

namespace CrestCore.Application;

/// The records iCloud sent that the session has not taken yet, with the server
/// fields and the engine state that came with them, which are saved only once
/// it has. So the saved cursor never passes a record this device did not take:
/// a launch that ends with some waiting fetches them again.
///
/// A merge rebuilds the session whatever number of records it takes, and
/// CloudKit delivers a long download in many small batches. So records wait
/// until the download ends, or until merging them would take only a small part
/// of the time that passed. `CloudTransportStore` guards it with its lock.
internal sealed class CloudArrivals {
    #region Types

    /// What one merge takes, and the session of the transport it belongs to.
    internal sealed record Batch(IReadOnlyList<SyncRecord> Records, IReadOnlyList<CloudRecordFields> Fields, byte[]? EngineState,
        long Generation);

    #endregion

    #region Static Variables

    /// The most records that wait, however long the download goes on.
    internal const int MostWaiting = 5_000;
    /// The least time the first record waits while a download goes on.
    internal static readonly TimeSpan LeastWait = TimeSpan.FromSeconds(2);
    /// How many times as long as the last merge took the next one waits, so
    /// merging takes a fifth of a long download at most.
    private const int WaitPerMerge = 4;

    #endregion

    #region Variables

    private readonly Dictionary<SyncRecordReference, SyncRecord> records = [];
    private readonly Dictionary<string, CloudRecordFields> fields = new(StringComparer.Ordinal);
    private byte[]? engineState;
    private DateTimeOffset since;
    private TimeSpan lastMerge;
    private bool isMerging;
    private long generation;

    /// Whether records or fields wait, or a merge is taking them, so that an
    /// engine state must wait as well.
    internal bool HoldsBack => isMerging || records.Count > 0 || fields.Count > 0;

    #endregion

    #region Actions - Arrivals

    /// Takes `arrived` and the server fields of the records that came. A
    /// record that arrives again replaces the copy that waits, since the cloud
    /// holds only the newest.
    internal void Add(IReadOnlyList<SyncRecord> arrived, IReadOnlyList<CloudRecordFields> updated, DateTimeOffset now) {
        if (records.Count == 0 && fields.Count == 0) since = now;
        foreach (var record in arrived) records[new(record.Kind, record.Id)] = record;
        foreach (var kept in updated) fields[kept.RecordName] = kept;
    }

    /// Keeps `state` until what waits was taken.
    internal void Hold(byte[] state) => engineState = state;

    /// Fields saved or forgotten since replace the ones that wait.
    internal void ForgetFields(IEnumerable<string> names) {
        foreach (var name in names) fields.Remove(name);
    }

    /// Drops everything that waits, and makes a merge under way save nothing
    /// of the transport's once it ends: the transport started over.
    internal void Discard() {
        records.Clear();
        fields.Clear();
        engineState = null;
        generation++;
    }

    #endregion

    #region Actions - Merging

    /// Whether what waits should be taken while the download goes on.
    internal bool IsDue(DateTimeOffset now) {
        if (records.Count >= MostWaiting) return true;
        var wait = lastMerge * WaitPerMerge;
        return now - since >= (wait > LeastWait ? wait : LeastWait);
    }

    /// Everything that waits, for one merge, or null when nothing does.
    internal Batch? Take() {
        if (records.Count == 0 && fields.Count == 0) return null;
        var batch = new Batch([.. records.Values], [.. fields.Values], engineState, generation);
        records.Clear();
        fields.Clear();
        engineState = null;
        isMerging = true;
        return batch;
    }

    /// The merge that took `batch` ended after `elapsed`. Answers the engine
    /// state to save with its fields: a newer one that arrived meanwhile when
    /// nothing else waits for a merge. Null leaves the saved one.
    internal byte[]? Finish(Batch batch, TimeSpan elapsed) {
        isMerging = false;
        lastMerge = elapsed;
        if (HoldsBack || engineState is not { } newer) return batch.EngineState;
        engineState = null;
        return newer;
    }

    /// Whether the transport is still the one `batch` was taken from.
    internal bool Belongs(Batch batch) => batch.Generation == generation;

    #endregion
}
