using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Decides what iCloud sync does on this device: when it starts, what a
/// start checks and in which order, when the first launch takes the cloud's
/// content, when an account change waits for the person and what their
/// choice applies, when a sync or a pull counts as a success, and when a
/// failed launch is retried. The platform takes the steps it answers, which
/// reach CloudKit and the transport, and reports what each came to; a result
/// for a start that is no longer current changes only what it must.
internal sealed class CloudSyncControl {
    #region Static Variables

    /// A launch that could not reach iCloud is retried this many times; a
    /// signed-out account heals through `ObserveCloudAccountAvailability`
    /// instead of through polling.
    private const int MaximumRetryAttempts = 3;

    #endregion

    #region Variables

    private readonly Lock gate = new();
    internal Lock Gate => gate;
    internal CloudTransportStore Transport { get; }
    internal IClock Clock { get; }
    /// Whether the session the core keeps in its file is still the disposable
    /// seed a first launch made, which the cloud's content replaces.
    internal Func<bool> SeedIsDisposable { get; }
    /// How many records the stored session's journal holds waiting to upload,
    /// read without the control's lock: the journal keeps a lock of its own.
    private readonly Func<int> pendingUploads;

    internal bool IsEnabled { get; set; } = true;
    internal bool CanReachCloud { get; set; }
    internal CloudAccountState Account { get; set; } = CloudAccountState.Checking;
    internal CloudSyncPhase Phase { get; set; } = CloudSyncPhase.Checking;
    internal CloudSyncProblem? Problem { get; private set; }
    internal string? FailureMessage { get; private set; }
    internal DateTimeOffset? LastAttemptAt { get; set; }
    internal DateTimeOffset? LastSuccessAt { get; private set; }
    internal int LastFetched { get; set; }
    internal int LastUploaded { get; set; }
    internal int Skipped { get; set; }
    internal int? ObservedCloud { get; set; }
    internal CloudContentComparison? Conflict { get; set; }
    internal bool RequiresAppUpdate { get; set; }
    internal bool CloudDataRemoved { get; set; }

    /// The platform holds a transport, started or starting.
    internal bool IsTransportLive { get; set; }
    /// A start, sync, pull or choice is under way.
    internal bool IsRunning { get; private set; }
    /// A sync was asked for while one was under way, which may have sent
    /// before the edits that asked for it were staged. A failure, turning
    /// sync off and an account change drop it.
    internal bool FollowUpRequested { get; private set; }
    internal bool AccountRestartRequested { get; set; }
    /// The current start; results for an earlier one are stale.
    internal long Attempt { get; private set; }
    internal bool RetryScheduled { get; set; }
    internal int RetryAttempts { get; private set; }

    #endregion

    #region Constructors

    public CloudSyncControl(CloudTransportStore transport, IClock clock, Func<bool> seedIsDisposable, Func<int> pendingUploads) {
        ArgumentNullException.ThrowIfNull(transport);
        ArgumentNullException.ThrowIfNull(clock);
        ArgumentNullException.ThrowIfNull(seedIsDisposable);
        ArgumentNullException.ThrowIfNull(pendingUploads);
        Transport = transport;
        Clock = clock;
        SeedIsDisposable = seedIsDisposable;
        this.pendingUploads = pendingUploads;
    }

    #endregion

    #region Actions - Intents

    /// Runs one intent and answers the status it left with the steps the
    /// platform takes next. Throws `Rejected` when the transport's state
    /// cannot be saved.
    public IReadOnlyList<Change> Handle(CloudSyncControlIntent intent) {
        ArgumentNullException.ThrowIfNull(intent);
        int pending = pendingUploads();
        lock (gate) {
            var steps = intent.Steps(this);
            return [new CloudSyncAdvanced(Status(pending), steps)];
        }
    }

    /// Checks the entitlement, the account, the seed and a waiting account
    /// decision, in that order, then starts the transport.
    internal List<CloudSyncStep> Start() {
        if (!IsEnabled || IsRunning || IsTransportLive) return [];
        IsRunning = true;
        Attempt++;
        if (!CanReachCloud) {
            Fail(CloudSyncProblem.NotConfigured);
            Account = CloudAccountState.CouldNotDetermine;
            return Finish();
        }
        return [Step(CloudSyncStepKind.CheckEntitlement)];
    }

    /// With an account decision waiting, this device's content is compared
    /// with the cloud's first.
    internal List<CloudSyncStep> AfterSeed(long start) {
        if (!Current(start)) return Finish();
        return Transport.AwaitsAccountDecision ? [Step(CloudSyncStepKind.CompareContent)] : StartTransport();
    }

    /// The transport starts over once this device took content; a start
    /// that is no longer current starts no transport.
    internal List<CloudSyncStep> ResetThenStart(long start, bool overwritesCloud) {
        if (!Reset(overwritesCloud, start) || !Current(start)) return Finish();
        return StartTransport();
    }

    /// Starts the transport unless one is already live. The start ends once
    /// it reports.
    internal List<CloudSyncStep> StartTransport() {
        if (IsTransportLive) return Finish();
        IsTransportLive = true;
        return [Step(CloudSyncStepKind.StartTransport)];
    }

    /// Has the running transport sync now, or starts sync when none runs.
    /// Asked while a start, sync, pull or choice is under way, it syncs once
    /// that ends; see `Finish`.
    internal List<CloudSyncStep> SyncNow() {
        if (!IsEnabled || Conflict is not null) return [];
        if (IsRunning) {
            FollowUpRequested = true;
            return [];
        }
        if (!IsTransportLive) return Start();
        return Begin(CloudSyncStepKind.SyncTransport);
    }

    #endregion

    #region Actions - Transitions

    /// Begins the work `kind` names for the current start, which runs until
    /// `Finish`.
    internal List<CloudSyncStep> Begin(CloudSyncStepKind kind, bool usesCloud = false) {
        IsRunning = true;
        LastAttemptAt = Clock.Now;
        Phase = CloudSyncPhase.Syncing;
        return [new(kind, Attempt, usesCloud)];
    }

    /// Makes every result still on its way stale: whatever begins next belongs
    /// to a start of its own.
    internal void Supersede() => Attempt++;

    /// Drops the transport and what waited on it, its start superseded, and
    /// answers whether one was live. With `restarts`, sync starts again once
    /// nothing is under way.
    internal bool Drop(bool restarts) {
        bool wasLive = IsTransportLive;
        Supersede();
        IsTransportLive = false;
        Conflict = null;
        AccountRestartRequested = restarts;
        FollowUpRequested = false;
        Rest();
        return wasLive;
    }

    /// Shows sync as it is before a start tells more.
    internal void Rest() => Phase = IsEnabled ? CloudSyncPhase.Checking : CloudSyncPhase.Disabled;

    #endregion

    #region Actions - Outcomes

    /// A sync that finished counts as a success unless this device's own
    /// edits could not be staged or saved meanwhile.
    internal List<CloudSyncStep> RecordSuccess(bool localChangesUnsaved) {
        if (localChangesUnsaved) {
            Fail(CloudSyncProblem.LocalChangesUnsaved);
            return [];
        }
        LastSuccessAt = Clock.Now;
        return Recover();
    }

    /// A batch the running transport moved counts as a success, whatever a
    /// sync still under way comes to.
    internal List<CloudSyncStep> RecordBatch() {
        LastSuccessAt = Clock.Now;
        return ClearRecoveredFailure();
    }

    /// Activity from a transport the system scheduler retried proves that
    /// it recovered, so an earlier error must not stay.
    internal List<CloudSyncStep> ClearRecoveredFailure() => IsRunning || !HasError ? [] : Recover();

    /// Sync works: no failure stands, and none is retried.
    private List<CloudSyncStep> Recover() {
        Phase = CloudSyncPhase.Ready;
        ClearFailure();
        return ForgetRetries();
    }

    /// Fails the sync for `message`. A sync asked for while it ran waits for
    /// the next one: what failed, often the connection, would fail it at once.
    internal void Fail(string message) {
        FailureMessage = message;
        Problem = null;
        Phase = CloudSyncPhase.Failed;
        FollowUpRequested = false;
    }

    /// Fails the sync for `problem`, which says its own words.
    internal void Fail(CloudSyncProblem problem) {
        Phase = CloudSyncPhase.Failed;
        Problem = problem;
        FailureMessage = null;
    }

    internal void ClearFailure() {
        Problem = null;
        FailureMessage = null;
    }

    private bool HasError => FailureMessage is not null || Problem is { ReportsError: true };

    /// Starts the transport's state over; a save that fails fails `start`
    /// while it is current.
    internal bool Reset(bool overwritesCloud, long start) {
        try {
            Transport.Reset(overwritesCloud);
            return true;
        } catch (Rejected rejected) when (rejected.Rejection is SaveFailed failed) {
            if (Current(start)) Fail(failed.Message);
            return false;
        }
    }

    /// What ending a start, sync, pull or choice leads to: a restart an
    /// account change asked for, a retry of a launch that could not reach
    /// iCloud, or else the sync asked for while it ran, when it did not fail
    /// and records still wait to upload. So an edit staged as the app leaves
    /// the screen reaches iCloud even when a sync that sent before it was
    /// under way, and a failure still shows.
    internal List<CloudSyncStep> Finish() {
        IsRunning = false;
        var steps = AccountRestartIfDue();
        steps.AddRange(RetryIfDue());
        bool followsUp = FollowUpRequested;
        FollowUpRequested = false;
        if (followsUp && steps.Count == 0 && Phase != CloudSyncPhase.Failed && PendingUploads() > 0) steps.AddRange(SyncNow());
        return steps;
    }

    internal List<CloudSyncStep> AccountRestartIfDue() =>
        AccountRestartRequested && !IsRunning ? [Step(CloudSyncStepKind.RestartAfterAccountChange)] : [];

    /// Retries a launch that ended without a working transport, a few times.
    private List<CloudSyncStep> RetryIfDue() {
        if (!IsEnabled || Conflict is not null || IsRunning || AccountRestartRequested || IsTransportLive || !CanReachCloud
            || RetryScheduled || RetryAttempts >= MaximumRetryAttempts || !Phase.IsRetryable) return [];
        RetryAttempts++;
        RetryScheduled = true;
        return [Step(CloudSyncStepKind.ScheduleRetry)];
    }

    /// Counts retries from none again, and cancels the one that waits.
    internal List<CloudSyncStep> ForgetRetries() {
        RetryAttempts = 0;
        return CancelRetry();
    }

    internal List<CloudSyncStep> CancelRetry() {
        if (!RetryScheduled) return [];
        RetryScheduled = false;
        return [Step(CloudSyncStepKind.CancelRetry)];
    }

    internal bool Current(long start) => IsEnabled && start == Attempt;

    internal CloudSyncStep Step(CloudSyncStepKind kind) => new(kind, Attempt, UsesCloud: false);

    internal static CloudSyncStep Step(CloudSyncStepKind kind, long start) => new(kind, start, UsesCloud: false);

    #endregion

    #region Actions - Queries

    /// The status, showing the phase as it reads while `pendingUploads`
    /// records wait to upload.
    internal CloudSyncStatus Status(int pendingUploads) => new(IsEnabled, Account, Phase.Showing(pendingUploads), Problem, FailureMessage,
        LastAttemptAt, LastSuccessAt, LastFetched, LastUploaded, ObservedCloud, Conflict, Skipped, RequiresAppUpdate, CloudDataRemoved);

    /// How many records wait to upload, read without the control's lock.
    internal int PendingUploads() => pendingUploads();

    #endregion
}
