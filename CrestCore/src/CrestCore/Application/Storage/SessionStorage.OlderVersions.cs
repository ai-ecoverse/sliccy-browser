using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class SessionStorage {
    #region Static Variables

    /// How soon the copy drops what the person removed, gathering what they
    /// remove next.
    private static readonly TimeSpan OwedCopyDelay = TimeSpan.FromSeconds(2);

    /// How long a daily copy leaves a launch to itself.
    private static readonly TimeSpan DailyCopyDelay = TimeSpan.FromSeconds(10);

    /// How soon a copy that failed is tried again.
    private static readonly TimeSpan FailedCopyDelay = TimeSpan.FromHours(1);

    #endregion

    #region Variables

    private readonly OlderVersionCopy olderCopy;

    /// Held while the copy is written, by the worker or as the app leaves. It
    /// is taken before the writer lock.
    private readonly Lock copying = new();

    /// The copy as the library knows it, or null while it has none it can
    /// read. Guarded by the writer lock.
    private OlderVersionStamp? olderStamp;

    /// How many saves removed something the copy may still hold, which tells a
    /// refresh that one did while it wrote. Guarded by the writer lock.
    private long forgettingSaves;

    /// The device records the copy holds, once this process wrote them there.
    private DeviceRecords? copiedDevice;

    /// The cloud transport's state as last saved.
    private CloudTransportRecord? writtenTransport;

    /// When the worker next refreshes the copy, in the milliseconds `due`
    /// counts. Guarded by the queue lock.
    private long? copyDue;

    /// Until when a copy that failed is left alone, in the same milliseconds.
    /// Guarded by the queue lock.
    private long copyRetry;

    #endregion

    #region Actions - Copy for older versions

    /// Has the worker refresh the copy when it is due. The caller holds the
    /// writer lock and the queue lock.
    private void ScheduleOlderCopy() {
        if (stopping || ledger is not { Session: not null, Journal: not null } || olderStamp?.IsDue(DateTimeOffset.UtcNow) == false) return;
        long latest = Environment.TickCount64 + (long)(olderStamp?.Owed == true ? OwedCopyDelay : DailyCopyDelay).TotalMilliseconds;
        latest = Math.Max(latest, copyRetry);
        if (copyDue <= latest) return;
        copyDue = latest;
        Monitor.Pulse(queue);
    }

    /// Refreshes the copy once it is due. The caller holds no lock.
    private void RefreshOlderCopy() {
        lock (queue) {
            if (stopping || copyDue is not { } at || at > Environment.TickCount64) return;
            copyDue = null;
        }
        if (WriteOlderCopy()) return;
        lock (queue) copyDue = copyRetry = Environment.TickCount64 + (long)FailedCopyDelay.TotalMilliseconds;
    }

    /// Writes what the library holds over the copy, without holding up a save.
    /// Answers whether it could: the copy is only a spare, so nothing that fails
    /// here ends the app, not even memory running out. An older version never
    /// runs beside this one, so nothing else writes the copy meanwhile.
    private bool WriteOlderCopy() {
        lock (copying) {
            try {
                LibraryLedger held;
                DeviceRecords device;
                CloudTransportRecord? transport;
                Dictionary<string, byte[]> receipts;
                long forgetting;
                lock (writing) {
                    RequireOpen();
                    (held, device, transport, forgetting) = (ledger, writtenDevice ?? DeviceRecords.Empty, writtenTransport, forgettingSaves);
                    receipts = new(writtenReceipts, StringComparer.Ordinal);
                }
                if (held is not { Session: { } session, Journal: { } journal }) return true;
                var stamp = olderCopy.Refresh(session, journal, device, transport, receipts, DateTimeOffset.UtcNow);
                lock (writing) {
                    RequireOpen();
                    StampOlderCopy(stamp with { Owed = forgetting != forgettingSaves });
                    copiedDevice = device;
                }
                return true;
            } catch (Exception) {
                return false;
            }
        }
    }

    private void StampOlderCopy(OlderVersionStamp stamp) {
        var changes = new LibraryChanges();
        changes.Add(LibraryFile.Spaces, stamp.Encode());
        library.Commit(changes);
        olderStamp = stamp;
    }

    /// Leaves the copy ready for an older version as the library closes, or as
    /// the process ends without closing it: what the person removed is gone
    /// from it, and it holds this device's windows and choices as they are now.
    /// The caller holds no lock.
    public void LeaveOlderCopy() {
        lock (copying) {
            OlderVersionStamp? left;
            lock (writing) left = closed ? null : olderStamp;
            if (left is not { } stamp) return;
            if (stamp.Owed) WriteOlderCopy();
            else LeaveDevice(stamp);
        }
    }

    /// Writes this device's windows and choices to the copy `stamp` describes,
    /// if they changed since. The caller holds the copy's lock.
    private void LeaveDevice(OlderVersionStamp stamp) {
        try {
            lock (writing) {
                if (writtenDevice is { } device && !device.Equals(copiedDevice) && olderCopy.RefreshDevice(device, stamp) is { } refreshed) {
                    StampOlderCopy(refreshed);
                    copiedDevice = device;
                }
            }
        } catch (Exception) {
            // The copy keeps the windows and choices it had.
        }
    }

    /// Writes `session` and `journal`, which took back what an older version
    /// changed in the copy, before returning. The copy is then owed a refresh.
    /// Throws `StorageException`, keeping both as they were.
    public void TakeBack(SessionState session, NativeSyncJournal journal) {
        lock (writing) {
            RequireOpen();
            var changes = new LibraryChanges();
            var next = ledger.Holding(session, journal, changes);
            if (olderStamp is { } stamp) changes.Add(LibraryFile.Spaces, stamp.Encode());
            library.Commit(changes);
            unrecordedDeletions = [.. Begun(session)];
            ledger = next;
        }
    }

    /// Keeps the session file an older version left as it is, in a `Recovery-`
    /// directory, before a refresh writes over what could not be taken back.
    /// Throws an IO failure.
    public void PreserveOlderCopy() => olderCopy.Preserve(folder.PreservedPath());

    #endregion
}
