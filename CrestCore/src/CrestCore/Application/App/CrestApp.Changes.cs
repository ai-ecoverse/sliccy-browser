using CrestCore.Contracts;

namespace CrestCore.Application;

public sealed partial class CrestApp {
    #region Variables

    /// Changes the core started itself, oldest first, until the host drains them.
    private readonly List<Change> pending = [];
    private readonly Lock pendingGate = new();
    private readonly Lock wakeGate = new();
    private Action? wake;
    private int wakesInFlight;
    private bool turnRequested;
    /// A change arrived in an empty batch while a call held the lock, so the
    /// host is owed a wake once that call lets go, unless it drains first.
    private bool wakeOwed;
    private readonly AskedQuestions asked = new();

    /// The questions still waiting on the person, as the changes that asked them.
    internal AskedQuestions AskedQuestions => asked;

    /// The changes waiting in the pending batch now, oldest first, which a
    /// turn reads to learn what a commit it made announced there.
    internal IReadOnlyList<Change> PendingChanges {
        get {
            lock (pendingGate) return [.. pending];
        }
    }

    #endregion

    #region Actions - Changes

    /// The changes the core started itself since the last drain, oldest first.
    /// A drain waits for a call that holds the lock, so it never takes part of
    /// what one report or cloud merge published. A Space a merge locked, or
    /// took away, takes its media sessions in the same drain, even while the
    /// merge still saves, and the files that kept its tabs' histories go too. A
    /// card a merge brought on screen has its page from then on.
    /// Engine commands a call from off the host's thread caused, such as a
    /// cloud merge closing a borrowed workspace's pages, are delivered on the
    /// thread that drains, before this returns.
    public IReadOnlyList<Change> Drain() {
        IReadOnlyList<Change> drained;
        lock (gate) {
            OpenShownPages();
            mediaSessions.Publish(Announce);
            pages.Histories?.Prune();
            drained = TakePending();
        }
        Deliver();
        return drained;
    }

    /// The changes the core started itself since the last drain, oldest first,
    /// which an intent answers under the lock.
    private IReadOnlyList<Change> TakePending() {
        lock (pendingGate) {
            var drained = pending.ToArray();
            pending.Clear();
            Volatile.Write(ref wakeOwed, false);
            return drained;
        }
    }

    /// Sets the callback that tells the host a drain has something for it, or
    /// removes it with null. The callback carries nothing, runs on whichever
    /// thread published the change, and is never called while the core holds
    /// a lock. When this returns, no earlier callback is still running. A
    /// callback set while changes wait is called at once, so the host hears
    /// the changes the core made before it could.
    public void SetWake(Action? value) {
        lock (wakeGate) wake = value;
        var spinner = new SpinWait();
        while (Volatile.Read(ref wakesInFlight) > 0) spinner.SpinOnce();
        bool waiting;
        lock (pendingGate) waiting = pending.Count > 0;
        if (value is not null && waiting) Wake();
    }

    /// The host finished a turn of its own thread, having drained after a
    /// wake. Work the core queued to follow the host's turn, such as a sync
    /// stage, may start. A drain the host runs inside a turn does not end it.
    public void EndTurn() => device.TurnEnded();

    /// Asks the host for a drain on its next turn, which ends the turn. An
    /// intent that asks waits to wake the host until it releases the lock.
    private void RequestTurn() {
        if (gate.IsHeldByCurrentThread) Volatile.Write(ref turnRequested, true);
        else Wake();
    }

    /// Wakes the host for the turn an intent asked for while it held the lock.
    private void WakeForRequestedTurn() {
        if (Interlocked.Exchange(ref turnRequested, false)) Wake();
    }

    /// Queues a change for the next drain. The host is woken only when the
    /// batch goes from empty to not empty; a drain is already due otherwise.
    /// A change announced while this thread holds the lock owes the wake to
    /// the call that holds it: an intent drains the batch before it returns,
    /// and a report or a cloud intent wakes the host once it lets go. What the
    /// change leads to is announced after it.
    private void Announce(Change change) {
        asked.Follow(change);
        bool wakes;
        lock (pendingGate) {
            wakes = pending.Count == 0;
            change.Join(pending);
        }
        change.Queued(this);
        if (!wakes) return;
        if (gate.IsHeldByCurrentThread) Volatile.Write(ref wakeOwed, true);
        else Wake();
    }

    /// Opens the pages of the cards a cloud merge brought on screen, and
    /// announces them.
    private void OpenShownPages() {
        var changes = new ChangeFeed();
        pages.OpenShown(new CoreTurn(this, changes));
        foreach (var opened in changes.Published) Announce(opened);
    }

    /// Lets go of the pages `putAway` names, on a device whose core releases
    /// its tabs' pages itself, and announces what that changed. Elsewhere the
    /// platform's own pages follow the change.
    internal void ReleasePages(TabPagePutAway putAway) {
        if (!device.Platform.Tabs.ManagesTabPageResidency) return;
        var changes = new ChangeFeed();
        pages.PutAway(putAway, new CoreTurn(this, changes));
        foreach (var released in changes.Published) Announce(released);
    }

    /// Wakes the host for changes announced while the lock was held and not
    /// drained since.
    private void WakeIfOwed() {
        if (Interlocked.Exchange(ref wakeOwed, false)) Wake();
    }

    /// Runs `commit` under the lock for a caller that answers the host no
    /// changes: what it publishes joins the pending batch, which the host is
    /// woken for once the lock is released, and the engine commands it issues
    /// are delivered after it. The caller holds no lock.
    internal void Commit(Action<CoreTurn> commit) {
        lock (gate) {
            var changes = new ChangeFeed();
            var turn = new CoreTurn(this, changes);
            commit(turn);
            pages.OpenShown(turn);
            pages.Histories?.Follow(turn);
            mediaSessions.Publish(changes.Publish);
            foreach (var change in changes.Published) Announce(change);
        }
        WakeIfOwed();
        WakeForRequestedTurn();
        Deliver();
    }

    private void Wake() {
        Action? target;
        lock (wakeGate) {
            target = wake;
            if (target is null) return;
            Interlocked.Increment(ref wakesInFlight);
        }
        try {
            target();
        } finally {
            Interlocked.Decrement(ref wakesInFlight);
        }
    }

    #endregion

    #region Actions - Timers

    /// Runs `elapsed` under the lock once `delay` passes, unless the timer
    /// this returns is disposed first, as a report runs: what it publishes
    /// arrives through the next drain, and the commands it issues are
    /// delivered after it. The caller keeps the timer while it waits.
    internal IDisposable After(TimeSpan delay, Action<CoreTurn> elapsed) => clock.After(delay, () => Commit(elapsed));

    #endregion
}
