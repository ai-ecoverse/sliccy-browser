using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// One change of a sync journal, which the authority accepts once it commits.
/// Its authority begins one at a time; disposing one uncommitted queues the
/// stage it replaced again.
internal sealed class NativeSyncTransaction : IDisposable {
    #region Variables

    internal NativeSyncAuthority Owner { get; }
    /// The thread that began this transaction, which completes it.
    internal int ThreadId { get; } = Environment.CurrentManagedThreadId;
    /// The queued stage this transaction stages, which commits only while it
    /// is the newest; null for one that always may.
    internal ulong? Sequence { get; }
    /// The queued stage this transaction replaced, queued again if it never
    /// commits.
    internal SyncStager.Request? Superseded { get; set; }
    internal bool IsSealed { get; set; }
    /// When the journal must be on disk once this commits.
    private Durability durability = Durability.BeforeReturn;
    private bool completed, committed;
    internal bool IsReadyToCommit => IsSealed && !completed;
    internal NativeSyncJournal Journal { get; private set; }

    #endregion

    #region Constructors

    internal NativeSyncTransaction(NativeSyncAuthority owner, ulong? sequence, NativeSyncJournal journal) {
        Owner = owner; Sequence = sequence; Journal = journal;
    }

    #endregion

    #region Actions - Sync

    /// Takes the cloud's word that it saved `uploaded`; see
    /// `NativeSyncJournal.Acknowledge`. A journal that only stops records
    /// waiting need not be on disk yet: a crash that loses it uploads the same
    /// versions once more.
    internal void Acknowledge(IReadOnlyList<UploadedRecord> uploaded) {
        var acknowledged = Journal.Acknowledge(uploaded).Fitting();
        if (acknowledged.HoldsRecordsOf(Journal)) durability = Durability.Eventual;
        Journal = acknowledged;
    }

    /// Takes `journal`, computed from this transaction's, as the journal it
    /// commits. Throws when the journal outgrows what sync keeps.
    internal void Adopt(NativeSyncJournal journal) => Journal = journal.Fitting();

    /// Takes `journal`, computed from this transaction's and already checked
    /// against what sync keeps, as the journal it commits.
    internal void AdoptChecked(NativeSyncJournal journal) => Journal = journal;

    /// Stages `session`, deleting each record it lost for the reason `removals`
    /// names for it, else for `reason`, marking each folder `emptied` names
    /// emptied instead, and dating tombstones and marks `now` seconds since
    /// 2001.
    internal void Stage(SessionState session, SyncDeletionReason reason,
        IReadOnlyDictionary<string, SyncDeletionReason> removals, double now, IReadOnlySet<string>? emptied = null) =>
        Journal = Journal.Stage(session, reason, now, removals, emptied).Fitting();

    internal bool Seal() => Owner.Seal(this);

    internal void Commit() {
        lock (NativeSessionAuthority.Gate) {
            // A paired session replacement may already have published this
            // journal under the same core lock as the browser revision.
            if (committed) return;
            if (completed) throw new InvalidOperationException("A sync transaction completes once.");
            Owner.Commit(this); completed = committed = true;
        }
    }

    /// Publishes a sealed journal after saving it, with the newest accepted
    /// session, when its session keeps a file, or after handing it over to be
    /// saved when it only takes the cloud's word for uploads, then tells the
    /// transport what it holds. A journal that a session replacement already
    /// saved and published is left alone. A failed save leaves the transaction
    /// pending for the caller to release.
    internal void CommitDurably() {
        lock (NativeSessionAuthority.Gate) {
            if (committed) return;
            if (completed || !IsSealed) throw new InvalidOperationException("A sync transaction is saved once it is sealed, and once.");
        }
        if (durability.WaitsForDisk) Owner.Session?.Storage?.SaveJournal(Journal);
        else Owner.Session?.Storage?.EnqueueJournal(Journal);
        Commit();
        Owner.AnnounceStaged();
    }

    /// Ends the transaction uncommitted and answers the queued stage it
    /// replaced, which the caller takes over instead of queuing it again.
    internal SyncStager.Request? Abandon() {
        var replaced = Superseded;
        Superseded = null;
        Dispose();
        return replaced;
    }

    public void Dispose() {
        lock (NativeSessionAuthority.Gate) {
            if (completed) return;
            completed = true;
        }
        Owner.Cancel(this);
    }

    #endregion
}
