using System.Text.Json;
using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

#region Types

/// What one intent of the cloud transport needs: the sync component the
/// session stages into, the time it runs at, where the identities repair gives
/// come from, and the lock the host's intents take, which a merge or
/// replacement commits holding, taken before its journal transaction.
internal sealed record CloudSyncTurn(NativeSyncAuthority Sync, DateTimeOffset Now, IIdSource Ids, Lock CommitGate);

#endregion

public sealed partial class NativeSessionAuthority {
    #region Static Variables

    /// How often a merge computed outside the lock is computed again when the
    /// journal moved meanwhile, or the intents that landed cannot be carried
    /// onto it, before it computes holding the lock.
    private const int ConvergenceAttempts = 3;

    #endregion

    #region Types

    /// What converging with the cloud's records makes: the journal, the session
    /// and the tabs repair gave a new identity, each with the tab whose image
    /// it wears.
    private sealed record Convergence(NativeSyncJournal Journal, SessionState Session, SessionTabEvents Events);

    /// A merge accepted before its save: the state it replaced and that
    /// state's revision, the state it accepted at `Revision`, the tabs repair
    /// gave a new identity, and the transaction that saves its journal.
    private sealed record AcceptedMerge(SessionState Previous, ulong PreviousRevision, SessionState Session, ulong Revision,
        SessionTabEvents Events, NativeSyncTransaction Transaction);

    #endregion

    #region Variables

    /// The merges this session published and is still saving. The
    /// workspaces that borrow from it keep a Space such a merge removed until
    /// the save ends: a failed save takes the merge back, but could not
    /// reopen them. Read and written holding the gate.
    private int mergesSaving;

    /// Whether this session is the disposable seed a first launch made, which
    /// never syncs.
    internal bool IsDisposableSeed {
        get {
            lock (Gate) return session.DisposableSeedMarker is not null;
        }
    }

    #endregion

    #region Actions - Cloud sync

    /// Runs one intent from the cloud transport at `now`, drawing the
    /// identities repair gives from `ids`, and saves what it changed before it
    /// returns; see `CloudSyncIntent`. It runs on the transport's thread,
    /// holding no lock. A merge or replacement is accepted and published
    /// holding `commitGate`, the lock the host's intents take, so what it
    /// publishes joins their order whole, and saved once it lets it go; an
    /// intent about the journal alone never takes it. Answers
    /// the intent's receipts: `SyncRecordsSkipped` when it left records out.
    /// Throws `Rejected`.
    internal IReadOnlyList<Change> Handle(CloudSyncIntent intent, DateTimeOffset now, IIdSource ids, Lock commitGate) {
        ArgumentNullException.ThrowIfNull(intent);
        ArgumentNullException.ThrowIfNull(ids);
        var records = intent.Apply(this, new CloudSyncTurn(AttachedSync(), now, ids, commitGate));
        return records?.Receipt ?? [];
    }

    /// The sync component this session stages into. Throws `Rejected` with
    /// `StoredSessionClosed` once the session closed, and `NoStoredSession`
    /// before a sync is attached.
    private NativeSyncAuthority AttachedSync() {
        lock (Gate) {
            if (released) throw new Rejected(new StoredSessionClosed());
            return sync ?? throw new Rejected(new NoStoredSession());
        }
    }

    /// Merges `records` into the session and its journal, or replaces both
    /// with them. The result is computed holding no lock and no journal
    /// transaction, from the session and the journal as they were once no
    /// transaction was in progress. It is accepted holding `commitGate`, then
    /// a transaction, then the gate, when the journal did not move meanwhile,
    /// with the intents that landed while it computed carried onto it; see
    /// `SessionState.Rebased`. When the journal moved, or those intents
    /// changed what the merge changed, it is computed again, a few times,
    /// then holding all three. An intent saved with its journal holds
    /// `commitGate` while it waits for a transaction, so a merge never waits
    /// for `commitGate` holding one; nor does it wait for a stage under way
    /// holding `commitGate`, but lets it go and tries again once the stage
    /// ends. The state is published before `commitGate` is released, and
    /// saved with its journal after, holding neither lock, so the host's
    /// intents wait for the file only when they save with their own journal,
    /// as moves and removals do, which begin their transaction once the
    /// merge's ends; the journal is published once it is saved, before this
    /// returns. A failed
    /// save leaves the journal and the file as they were, and takes the
    /// merge back unless an intent edited the session since. The stages
    /// still queued are superseded before each computation, and a merge
    /// deletes each record their edits removed for the reason of the edit
    /// that removed it; a merge that never commits queues them again. Stages
    /// queued while it computed stage the state it accepted.
    internal void Converging(NativeSyncAuthority sync, IncomingSyncRecords records, bool replacing, DateTimeOffset now,
        IIdSource ids, Lock commitGate, bool seedOnly = false) {
        // The stages this merge superseded, until the transaction that commits it takes them over.
        var superseded = sync.Supersede();
        AcceptedMerge? accepted = null;
        bool publishFailed = false;
        Convergence? computed = null;
        NativeSyncJournal? journal = null;
        SessionState? basis = null;
        IReadOnlySet<Guid> away;
        bool staging = false;
        try {
            for (int attempt = 0; accepted is null;) {
                if (staging) {
                    // A stage was under way: once it ends, the same merge tries again.
                    sync.AwaitSettled();
                    staging = false;
                } else if (attempt++ >= ConvergenceAttempts) {
                    computed = null;
                } else {
                    lock (Gate) {
                        journal = sync.Settled();
                        superseded = SyncStager.Request.Covering(superseded, sync.Supersede());
                        (basis, away) = (IntentBasis(), lentTabs.Keys.ToHashSet());
                    }
                    if (seedOnly && basis.DisposableSeedMarker is null) {
                        sync.Requeue(superseded);
                        return;
                    }
                    computed = Converge(journal, superseded, basis, away, records, replacing, now, ids);
                }
                sync.RequireNoTransactionHeldHere();
                lock (commitGate) {
                    // The lock the host's intents take is never held waiting for a stage.
                    if (sync.TryBeginTransaction() is not { } transaction) {
                        staging = true;
                        continue;
                    }
                    transaction.Superseded = superseded;
                    superseded = null;
                    try {
                        lock (Gate) {
                            if (computed is null) {
                                Supersede(sync, transaction);
                                var current = IntentBasis();
                                if (seedOnly && current.DisposableSeedMarker is null) {
                                    transaction.Dispose();
                                    return;
                                }
                                computed = Converge(transaction.Journal, transaction.Superseded, current,
                                    lentTabs.Keys.ToHashSet(), records, replacing, now, ids);
                            } else if (!ReferenceEquals(transaction.Journal, journal) || Rebased(computed, basis!, seedOnly, now) is not { } rebased) {
                                superseded = transaction.Abandon();
                                continue;
                            } else {
                                computed = rebased;
                            }
                            accepted = Accepting(sync, transaction, computed);
                        }
                    } catch {
                        transaction.Dispose();
                        throw;
                    }
                    Published(accepted.Previous, accepted.Session, followUp: null, accepted.Events);
                }
            }
        } catch (Exception error) when (accepted is null) {
            sync.Requeue(superseded);
            throw Refusal(error);
        } catch {
            publishFailed = true;
            throw;
        } finally {
            // An accepted merge holds its transaction until it saves, even
            // when publishing it failed, whose failure is the one that goes on.
            if (accepted is not null) {
                try {
                    Saving(sync, accepted, commitGate);
                } catch when (publishFailed) {
                }
            }
        }
    }

    /// `computed`, a merge made from `basis`, with the intents that landed
    /// since carried onto it; null when they cannot be, or when the session
    /// it replaces must still be the disposable seed it was computed from.
    /// A Space both changed must need no repair, which the merge gave only
    /// its own changes. Carrying them only spares computing again, so
    /// anything that stops it, a rule the result breaks included, computes
    /// again instead. The caller holds the gate.
    private Convergence? Rebased(Convergence computed, SessionState basis, bool seedOnly, DateTimeOffset now) {
        var current = IntentBasis();
        if (ReferenceEquals(current, basis)) return computed;
        if (seedOnly) return null;
        try {
            if (computed.Session.Rebased(basis, current) is not { } rebased) return null;
            var sides = computed.Session.Spaces.Concat(current.Spaces).ToHashSet(ReferenceEqualityComparer.Instance);
            if (rebased.Spaces.Any(space => !sides.Contains(space) && !NativeSessionMaintenance.NeedsNoRepair(space, now))) return null;
            Validate(rebased);
            ValidateBorrowedSession(rebased);
            return computed with { Session = rebased };
        } catch (Exception) {
            return null;
        }
    }

    /// Accepts `computed` before its journal, which `transaction` takes, is
    /// saved, without handing it to storage to save behind: `Saving` saves
    /// it with the journal. The stages still queued stage it instead of the
    /// states they were queued for. The caller holds the lock the host's
    /// intents take and the gate.
    private AcceptedMerge Accepting(NativeSyncAuthority sync, NativeSyncTransaction transaction, Convergence computed) {
        Validate(computed.Session);
        ValidateBorrowedSession(computed.Session);
        transaction.AdoptChecked(computed.Journal);
        _ = transaction.Seal();
        var (previous, previousRevision) = (session, Revision);
        session = computed.Session;
        Revision = checked(Revision + 1);
        mergesSaving++;
        identities.Accepted(previous, session);
        sync.Rebase(session);
        return new(previous, previousRevision, session, Revision, computed.Events, transaction);
    }

    /// Saves the state a merge accepted with its journal, holding no lock,
    /// then publishes the journal. A failed save leaves the journal and the
    /// file as they were; see `Reverting`.
    private void Saving(NativeSyncAuthority sync, AcceptedMerge accepted, Lock commitGate) {
        var transaction = accepted.Transaction;
        try {
            try {
                SessionState filed;
                lock (Gate) filed = Filed(accepted.Session);
                storage?.SaveAccepted(filed, accepted.Revision, transaction.Journal);
            } catch (Exception error) {
                Reverting(sync, accepted, transaction.Abandon(), commitGate);
                throw Refusal(error);
            }
            transaction.Commit();
        } finally {
            // The workspaces that borrow from this one follow what it holds once the save ended either way, inside
            // the lock the host's intents take, as a borrower closes only there.
            lock (commitGate) {
                Device? target;
                lock (Gate) {
                    mergesSaving--;
                    target = device;
                }
                target?.FollowOwner(this);
            }
        }
        sync.AnnounceStaged();
    }

    /// Takes back the state a merge accepted and could not save, unless an
    /// intent edited the session since, which then keeps what the merge
    /// brought for its next stage to record. The stages the merge took over,
    /// `superseded`, queue again to stage the session as it is now.
    private void Reverting(NativeSyncAuthority sync, AcceptedMerge accepted, SyncStager.Request? superseded, Lock commitGate) {
        sync.RequireNoTransactionHeldHere();
        lock (commitGate) {
            SessionState current;
            bool reverting;
            lock (Gate) {
                reverting = ReferenceEquals(session, accepted.Session);
                if (reverting) {
                    session = accepted.Previous;
                    Revision = accepted.PreviousRevision;
                    identities.Accepted(accepted.Session, session);
                }
                current = session;
            }
            sync.Requeue(SyncStager.Request.Covering(superseded, sync.Supersede()));
            sync.Rebase(current);
            if (reverting) Published(accepted.Session, current, followUp: null, SessionTabEvents.None);
        }
    }

    /// Makes `transaction` cover the stages queued since it last superseded
    /// them. The caller holds the gate.
    private static void Supersede(NativeSyncAuthority sync, NativeSyncTransaction transaction) =>
        transaction.Superseded = SyncStager.Request.Covering(transaction.Superseded, sync.Supersede());

    /// The journal and session `records` make of `basis` and `journal`, once
    /// the edits of the stages `superseded` replaced are deleted for their
    /// reasons, at `now`, with the tabs repair gave a new identity. The tabs
    /// `away` names stay out of the session: they are lent to a workspace.
    private Convergence Converge(NativeSyncJournal journal, SyncStager.Request? superseded, SessionState basis, IReadOnlySet<Guid> away,
        IncomingSyncRecords records, bool replacing, DateTimeOffset now, IIdSource ids) {
        if (!replacing) records.RequireSameSpaces(journal);
        var emptySpace = SpaceTemplate.Ordinary.Make(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid, number: 1, now);
        var superseding = superseded?.Removals ?? SyncRemovals.None;
        var result = NativeSyncSessionTransition.Prepare(journal, basis, records.Batch(), replacing, now, emptySpace, Access, ids,
            superseding.Reasons(SyncDeletionReason.Superseded), superseding.Emptied, away);
        return new(result.Journal.Fitting(), result.Session, new(Copies(basis, result.Session, result.Origins), Favicon: null));
    }

    /// The tabs repair gave a new identity that the session held before, each
    /// with the tab it was.
    private static IReadOnlyList<SessionTabCopy> Copies(SessionState basis, SessionState next, IReadOnlyList<NativeSessionMaintenance.TabOrigin> origins) {
        var held = basis.Spaces.SelectMany(space => space.Tabs.Select(tab => (space.Id, tab.Id))).ToHashSet();
        var copies = new List<SessionTabCopy>();
        foreach (var origin in origins) {
            var space = next.Spaces[origin.SpaceIndex];
            var copy = space.Tabs[origin.TabIndex].Id;
            var source = (origin.SourceSpaceId, origin.SourceTabId);
            if (copy != source.Item2 && held.Contains(source)) copies.Add(new(source.Item2, copy));
        }
        return copies;
    }

    /// Rebases the journal above `records`, the cloud's, from the session as
    /// it is, so every record waits to upload, and saves the journal. The
    /// session does not change. The stages still queued are superseded first,
    /// and each record their edits removed is deleted for the reason of the
    /// edit that removed it; a transaction that never commits queues them
    /// again.
    internal void Overwriting(NativeSyncAuthority sync, IncomingSyncRecords records, DateTimeOffset now) {
        var superseded = sync.Supersede();
        var transaction = sync.BeginTransaction();
        transaction.Superseded = superseded;
        try {
            SessionState basis;
            lock (Gate) {
                Supersede(sync, transaction);
                basis = IntentBasis();
            }
            var removals = (transaction.Superseded?.Removals ?? SyncRemovals.None).Reasons(SyncDeletionReason.Superseded);
            transaction.Adopt(transaction.Journal.Overwrite(basis, records.Batch(),
                StoredSessionCodec.Seconds(now), removals));
            _ = transaction.Seal();
            transaction.CommitDurably();
        } catch (Exception error) {
            transaction.Dispose();
            throw Refusal(error);
        }
    }

    /// Takes the cloud's word that it saved `uploaded`. The journal is saved
    /// before this returns when that wrote a record again, and within
    /// `Durability.Eventual` otherwise. The session does not change.
    internal static void Acknowledging(NativeSyncAuthority sync, IReadOnlyList<UploadedRecord> uploaded) {
        ArgumentNullException.ThrowIfNull(uploaded);
        var transaction = sync.BeginTransaction();
        try {
            transaction.Acknowledge(uploaded);
            _ = transaction.Seal();
            transaction.CommitDurably();
        } catch (Exception error) {
            transaction.Dispose();
            throw Refusal(error);
        }
    }

    /// The rejection `error`, a failure to take the cloud's records, stands
    /// for. A save that failed is `SaveFailed`; a rule that names a flaw of
    /// the records is `InvalidSyncRecords` with that flaw; a rule that names
    /// only how a stage fails, such as a journal that cannot record the
    /// result, is `SyncStagingRefused`; and a failure no rule names is
    /// `InvalidSyncRecords` with `Unexpected`, never a fault the host sees.
    private static Rejected Refusal(Exception error) => error switch {
#if CREST_CROSS_CHECKS
        // A cross-check that disagreed is a fault in the core that tests must see.
        System.Diagnostics.UnreachableException => throw error,
#endif
        Rejected { Rejection: InvalidSession { Flaw: SessionFlaw.SharedProfile } } =>
            new(new InvalidSyncRecords(SyncRecordFlaw.SharedProfile, null)),
        Rejected { Rejection: InvalidSession } => new(new InvalidSyncRecords(SyncRecordFlaw.Unexpected, null)),
        Rejected rejected => rejected,
        StorageException storage => new(new SaveFailed(storage.Reason)),
        SyncRecordsFlawedException flawed => new(new InvalidSyncRecords(flawed.Flaw, flawed.Subject)),
        BrowserRuleException { Rule.RecordFlaw: { } flaw } => new(new InvalidSyncRecords(flaw, null)),
        BrowserRuleException { Rule.StagingFailure: { } failure } => new(new SyncStagingRefused(failure)),
        JsonException or KeyNotFoundException or FormatException => new(new InvalidSyncRecords(SyncRecordFlaw.MalformedRecord, null)),
        _ => new(new InvalidSyncRecords(SyncRecordFlaw.Unexpected, null))
    };

    #endregion

    #region Actions - Uploads

    /// The records of this session's journal that wait to upload; none while
    /// it is a disposable seed. Throws `Rejected` as `AttachedSync` does.
    internal PendingUploadList Answer(PendingUploads query) {
        ArgumentNullException.ThrowIfNull(query);
        var (journal, uploadsNothing) = SyncedJournal();
        return new(uploadsNothing ? [] : journal.PendingReferences());
    }

    /// The journal this session's sync accepted last, and whether this session
    /// is a disposable seed, which uploads nothing. Throws `Rejected` as
    /// `AttachedSync` does.
    internal (NativeSyncJournal Journal, bool UploadsNothing) SyncedJournal() {
        lock (Gate) return (AttachedSync().Snapshot, session.DisposableSeedMarker is not null);
    }

    #endregion
}
