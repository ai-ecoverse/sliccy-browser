namespace CrestCore.Application;

/// The work ad blocking runs off the app's lock, so closing the core can wait
/// for all of it. `gate` is the library's lock.
internal sealed class FilterWorkers(Lock gate) {
    #region Variables

    /// Every worker that may still run, including one a newer worker replaced
    /// while it announced what it made.
    private readonly List<Task> running = [];
    /// The worker started last, which the next one waits for.
    private Task last = Task.CompletedTask;

    /// Whether the library stopped, after which no worker starts.
    internal bool HasStopped { get; private set; }

    #endregion

    #region Actions - Lifetime

    /// Runs `work` on a worker that `Stop` waits for and answers it, once the
    /// workers started before it end: each reads every list in force, and a
    /// phone has no room for two at once. The caller holds the lock.
    internal Task Start(Action work) {
        running.RemoveAll(worker => worker.IsCompleted);
        last = last.ContinueWith(_ => work(), CancellationToken.None, TaskContinuationOptions.None, TaskScheduler.Default);
        running.Add(last);
        return last;
    }

    /// Has `Stop` wait for `work` too.
    internal void Add(Task work) {
        lock (gate) running.Add(work);
    }

    /// Starts no worker from now on, and waits for every one that runs. A
    /// worker that failed stays unreported, as it was while the library ran.
    internal void Stop() {
        Task[] rest;
        lock (gate) {
            HasStopped = true;
            rest = [.. running];
        }
        Task.WhenAll(rest).ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing).GetAwaiter().GetResult();
    }

    #endregion
}
