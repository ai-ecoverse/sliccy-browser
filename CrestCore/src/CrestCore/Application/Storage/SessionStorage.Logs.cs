using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class SessionStorage {
    #region Static Variables

    /// How soon the library's logs are emptied once something was removed,
    /// gathering what is removed next.
    private static readonly TimeSpan RemovalLogsDelay = TimeSpan.FromSeconds(2);

    /// How long a launch is left to itself before they are emptied of what a
    /// process that never closed the library left.
    private static readonly TimeSpan LaunchLogsDelay = TimeSpan.FromSeconds(10);

    /// How soon logs that could not be emptied are tried again.
    private static readonly TimeSpan FailedLogsDelay = TimeSpan.FromHours(1);

    #endregion

    #region Variables

    /// When the worker next empties the library's logs, in the milliseconds
    /// `due` counts. Guarded by the queue lock.
    private long? logsDue;

    #endregion

    #region Actions - Emptying logs

    /// Has the worker empty the library's logs within `delay`, or sooner when
    /// it already must. The caller doesn't hold the queue lock.
    private void EmptyLogsWithin(TimeSpan delay) {
        long latest = Environment.TickCount64 + (long)delay.TotalMilliseconds;
        lock (queue) {
            if (stopping || logsDue <= latest) return;
            logsDue = latest;
            Monitor.Pulse(queue);
        }
    }

    /// Empties the library's logs once that is due, after everything unwritten
    /// was written. The caller holds no lock.
    private void EmptyLogs() {
        lock (queue) {
            if (stopping || logsDue is not { } at || at > Environment.TickCount64) return;
            logsDue = null;
        }
        try {
            lock (writing) {
                library.EmptyLogs();
                managed?.EmptyLogs();
            }
        } catch (StorageException) {
            EmptyLogsWithin(FailedLogsDelay);
        }
    }

    #endregion
}
