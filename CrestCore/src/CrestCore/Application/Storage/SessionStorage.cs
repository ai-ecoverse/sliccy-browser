using CrestCore.Contracts;

namespace CrestCore.Application;

/// Everything the core keeps on disk in the host's storage directory: the
/// library, which holds the session, its journal and this device's records in
/// a file each (see `Library`), and `session.sqlite`, the copy older versions
/// open (see `OlderVersionCopy`).
///
/// One writer at a time writes the library. Accepted revisions are saved
/// behind by one worker thread, which gathers them for as long as the most
/// urgent of them may wait (see `Durability`), always writes the newest one
/// and never an older revision over a newer one. Durable saves write on the
/// caller's thread before the revision is published. A journal is always
/// written in one save with the newest accepted session, so the journal is
/// never ahead of the session on disk. A save writes only the rows that
/// changed.
///
/// A journal that only takes the cloud's word for uploads touches every
/// record it names. It therefore waits `Durability.Eventual` for the next
/// journal saved, which holds it, and a save of anything else leaves it
/// waiting. A caller that asks for what is unwritten has it written too.
///
/// Everything the library is handed to write takes the next file revision:
/// each accepted session revision, each change to this device's saved windows,
/// and a journal that waited, once it must be written. `PendingRevision`
/// answers the newest one not on disk yet, and `Saved` announces each newer
/// revision up to which everything is on disk.
///
/// The writer lock is never taken while the session gate is held, and changes
/// are announced only after every storage lock is released.
internal sealed partial class SessionStorage : IDisposable {
    #region Types

    /// The newest value of one kind the file was handed and has not written.
    /// It supersedes every earlier one, so writing it writes them all:
    /// `Revision` is the file revision it was handed at, and `Since` the
    /// oldest file revision of its kind still unwritten.
    private sealed record Unwritten<T>(T Value, ulong Revision, ulong Since) {
        #region Actions - Revisions

        /// `value`, handed at `revision`, in place of `earlier`.
        public static Unwritten<T> Replacing(Unwritten<T>? earlier, T value, ulong revision) =>
            new(value, revision, earlier?.Since ?? revision);

        /// What stays unwritten once the value handed at `written` is on disk:
        /// nothing when that was this one, or this newer one.
        public Unwritten<T>? After(ulong written) =>
            Revision <= written ? null : this with { Since = Math.Max(Since, written + 1) };

        #endregion
    }

    #endregion

    #region Static Variables

    /// The `user_version` of a session file, the one every version before the
    /// library wrote.
    internal const int StorageVersion = 1;
    internal const string WalSuffix = "-wal";
    /// Beside a database while it is open or was not closed: its WAL, the WAL's
    /// index, and the rollback journal of one that keeps no WAL.
    private static readonly string[] SidecarSuffixes = [WalSuffix, "-shm", "-journal"];
    /// Beside the session file while a restore is under way.
    private const string RestoreMarkerSuffix = ".restore-pending";
    private const UnixFileMode OwnerOnly = UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute;

    #endregion

    #region Variables

    private readonly LibraryFolder folder;
    private readonly Library library;
    private readonly Action<Change> announce;
    private readonly Thread worker;
    /// Guards what is unwritten, the revisions handed out and the worker's
    /// wake-up; the worker waits on it.
    private readonly object queue = new();
    /// One writer at a time, and the only owner of the library.
    private readonly Lock writing = new();
    /// What the library holds, as last saved.
    private LibraryLedger ledger;
    /// The raw bytes of any active login-vault deletion receipts, which stay
    /// small and are verified against the library before replay or completion.
    private readonly Dictionary<string, byte[]> writtenReceipts;
    /// The newest accepted session revision not yet written.
    private Unwritten<(SessionState Session, ulong Revision)>? pending;
    /// The newest device records not yet written, and those the library
    /// holds, or null while its device store could not be read.
    private Unwritten<DeviceRecords>? pendingDevice;
    private DeviceRecords? writtenDevice;
    /// The newest journal that only takes the cloud's word for uploads, and the
    /// latest the worker writes it, in the milliseconds `due` counts.
    private (NativeSyncJournal Journal, long Latest)? confirmed;
    /// That journal once it must be written.
    private Unwritten<NativeSyncJournal>? pendingJournal;
    /// The newest session revision handed to the file or saved durably, and
    /// the newest one the file holds.
    private ulong handedRevision, writtenRevision;
    /// The newest file revision handed out, and the newest one `Saved` named.
    private ulong fileRevision, savedRevision;
    /// When the worker next writes everything unwritten, in the milliseconds
    /// `Environment.TickCount64` counts, or null while nothing asks it to: a
    /// write that failed leaves what it took for the next one.
    private long? due;
    /// Until when the process may stop at any moment, in the same milliseconds:
    /// a caller asked for what is unwritten, as it does before a quit, sleep or
    /// the background, and pages go on reporting until then.
    private long mayStopUntil;
    private bool stopping, closed;

    /// The host's storage directory.
    public string Directory { get; }

    /// What the device store held when the library was opened.
    public DeviceRecords? Device { get; }

    /// The cloud transport's state the device store held when the library was
    /// opened, or null while it held none.
    public CloudTransportRecord? CloudTransport { get; }

    /// Whether a restore, a mended file or a replaced session left the
    /// cloud-recovery marker for the transport to start over from a full pull.
    public bool CloudRecoveryRequested => folder.CloudRecoveryRequested;

    /// The newest file revision handed to the file and not yet on disk, or null.
    public ulong? PendingRevision {
        get {
            lock (queue) return WrittenThrough < fileRevision ? fileRevision : null;
        }
    }

    /// Whether the library holds a session.
    public bool HoldsSession {
        get {
            lock (writing) return ledger.Session is not null;
        }
    }

    /// The newest file revision up to which everything is on disk. The caller
    /// holds the queue lock.
    private ulong WrittenThrough =>
        new[] { pending?.Since, pendingDevice?.Since, pendingJournal?.Since, managedSince }.Min() is { } unwritten ? unwritten - 1 : fileRevision;

    #endregion

    #region Constructors

    private SessionStorage(string directory, LibraryFolder folder, Library library, LibraryContents contents, OlderVersionCopy olderCopy, DeviceRecords? device,
        CloudTransportRecord? cloudTransport, Action<Change> announce) {
        Directory = directory;
        this.folder = folder;
        this.library = library;
        ledger = contents.Ledger;
        writtenReceipts = new(contents.Receipts, StringComparer.Ordinal);
        this.olderCopy = olderCopy;
        olderStamp = contents.OlderCopy;
        Device = device;
        CloudTransport = cloudTransport;
        writtenDevice = device;
        writtenTransport = cloudTransport;
        this.announce = announce;
        logsDue = Environment.TickCount64 + (long)LaunchLogsDelay.TotalMilliseconds;
        worker = new Thread(Run) { IsBackground = true, Name = "Crest session storage" };
        worker.Start();
    }

    /// Opens the library in `directory`, creating both when absent, and answers
    /// what it held in `loaded`. A session file an earlier version left is
    /// moved into a new library first, and one an older version changed since
    /// comes back in `loaded.Older`. `mended` names the files whose last good
    /// copy stands in for them. Throws `Rejected` naming why the directory
    /// cannot be used. `buttons` say how the platform stands a window's, which
    /// the layout the device keeps is read by.
    public static SessionStorage Open(string directory, WindowButtonsRule buttons, Action<Change> announce, out StoredSession loaded,
        out IReadOnlyList<LibraryFile> mended) {
        ArgumentException.ThrowIfNullOrWhiteSpace(directory);
        ArgumentNullException.ThrowIfNull(buttons);
        ArgumentNullException.ThrowIfNull(announce);
        if (File.Exists(RestoreMarker(directory))) throw new Rejected(new StorageRestoreInterrupted());
        try {
            CreateDirectory(directory);
            var folder = new LibraryFolder(directory);
            var olderCopy = new OlderVersionCopy(directory);
            // A session file is read once: the move answers what it held, with what only an older version stored in it.
            var moved = folder.Exists ? null : olderCopy.MoveInto(folder);
            if (!folder.Exists) folder.MakeEmpty();
            var library = folder.Open(buttons, out var contents, out mended);
            if (moved is null && contents.Ledger.Session is null && olderCopy.HoldsSession()) {
                // An older version started the first session after this one made its files and stopped.
                library.Dispose();
                folder.Discard();
                moved = olderCopy.MoveInto(folder);
                library = folder.Open(buttons, out contents, out mended);
            }
            try {
                library.TakeOwed();
                if (mended.Count > 0) folder.RequestCloudRecovery();
                if (mended.Any(file => file.HoldsSession) && contents.Ledger.Journal is { } journal) {
                    var changes = new LibraryChanges();
                    var ledger = contents.Ledger.Holding(session: null, journal.Recovered(Guid.NewGuid()), changes);
                    library.Commit(changes);
                    contents = contents with { Ledger = ledger };
                }
                var (older, now) = contents.Ledger.Session is null ? (null, contents.OlderCopy)
                    : olderCopy.Changed(contents.OlderCopy, buttons, DateTimeOffset.UtcNow);
                if (contents.Ledger.Session is not null && now is null && olderCopy.Exists) SetAside(olderCopy, folder);
                if (older is { DeviceParts.Count: > 0 })
                    library.Device.InTransaction(() => {
                        foreach (var part in older.DeviceParts) part.Write(library.Device, older.Device, written: null);
                    });
                loaded = new(contents.Ledger.Session, contents.Ledger.Journal, moved?.LegacySelection, contents.SyncedFieldsVersion) { Older = older };
                return new(directory, folder, library, contents with { OlderCopy = now }, olderCopy, ReadDevice(library.Device, buttons), ReadCloudTransport(library.Device), announce);
            } catch {
                library.Dispose();
                throw;
            }
        } catch (StorageException error) {
            throw new Rejected(new StorageUnreadable(error.Reason));
        } catch (IOException) {
            throw new Rejected(new StorageUnreadable(StorageFailure.Unavailable));
        } catch (UnauthorizedAccessException) {
            throw new Rejected(new StorageUnreadable(StorageFailure.ReadOnly));
        }
    }

    #endregion

    #region Actions - Opening

    internal static void CreateDirectory(string directory) {
        if (OperatingSystem.IsWindows()) System.IO.Directory.CreateDirectory(directory);
        else System.IO.Directory.CreateDirectory(directory, OwnerOnly);
    }

    internal static string[] WithSidecars(string path) => [path, .. SidecarSuffixes.Select(suffix => path + suffix)];

    private static string RestoreMarker(string directory) => Path.Combine(directory, OlderVersionCopy.FileName) + RestoreMarkerSuffix;

    /// Keeps what an older version may have changed in a session file that
    /// can't be read, before a refresh writes over it.
    private static void SetAside(OlderVersionCopy olderCopy, LibraryFolder folder) {
        try {
            olderCopy.Preserve(folder.PreservedPath());
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
            // The library opens all the same.
        }
    }

    /// The device store, or null when it cannot be read: the session never
    /// depends on it, and the next write rewrites every part of it.
    private static DeviceRecords? ReadDevice(SqliteConnection source, WindowButtonsRule buttons) {
        try {
            return source.ReadDevice(buttons);
        } catch (StorageException) {
            return null;
        }
    }

    /// The cloud transport's state, or null when the store keeps none or it
    /// cannot be read: the transport then starts over from a full pull.
    private static CloudTransportRecord? ReadCloudTransport(SqliteConnection source) {
        try {
            return source.ReadCloudTransport();
        } catch (StorageException) {
            return null;
        }
    }

    #endregion

    #region Actions - Saving

    /// Hands the worker a published revision to save behind, at the next file
    /// revision, within the time `durability` leaves it. A revision no newer
    /// than one already handed or saved durably is ignored.
    public void Enqueue(SessionState session, ulong revision, Durability durability) {
        ArgumentNullException.ThrowIfNull(session);
        ArgumentNullException.ThrowIfNull(durability);
        lock (queue) {
            if (stopping || revision <= handedRevision) return;
            handedRevision = revision;
            pending = Unwritten<(SessionState, ulong)>.Replacing(pending, (session, revision), ++fileRevision);
            WriteWithin(Wait(durability));
        }
    }

    /// Writes `session` at `revision`, with `journal` when it changed, before
    /// returning. Throws `StorageException` and leaves the library as it was
    /// when the write fails.
    public void Save(SessionState session, ulong revision, NativeSyncJournal? journal = null) {
        ArgumentNullException.ThrowIfNull(session);
        Announce(Write(session, revision, journal));
    }

    /// Writes `journal` before returning, in one save with `session`,
    /// which was accepted at `revision` and handed to no worker, or with a
    /// newer accepted session that is not on disk yet; with none when the
    /// library holds a newer one already. Throws `StorageException` and leaves
    /// the library as it was when the write fails.
    public void SaveAccepted(SessionState session, ulong revision, NativeSyncJournal journal) {
        ArgumentNullException.ThrowIfNull(session);
        ArgumentNullException.ThrowIfNull(journal);
        Saved? saved;
        lock (writing) {
            bool superseded;
            lock (queue) superseded = revision <= writtenRevision || pending is { } next && next.Value.Revision > revision;
            saved = superseded ? Write(null, 0, journal) : Write(session, revision, journal);
        }
        Announce(saved);
    }

    /// Writes `journal` before returning, in one save with the newest
    /// accepted session that is not on disk yet.
    public void SaveJournal(NativeSyncJournal journal) {
        ArgumentNullException.ThrowIfNull(journal);
        Announce(Write(null, 0, journal));
    }

    /// Hands the worker `journal`, which only takes the cloud's word for
    /// uploads, to write within `Durability.Eventual`. The next journal saved
    /// holds it, and takes its place. What a crash loses of it uploads once
    /// more, at the version the cloud holds.
    public void EnqueueJournal(NativeSyncJournal journal) {
        ArgumentNullException.ThrowIfNull(journal);
        lock (queue) {
            if (stopping) return;
            long latest = Environment.TickCount64 + (long)Wait(Durability.Eventual).TotalMilliseconds;
            confirmed = (journal, Math.Min(confirmed?.Latest ?? latest, latest));
            Monitor.Pulse(queue);
        }
    }

    /// Writes the first session into a file that holds none, with the journal
    /// that goes with it. Throws `StorageException` when the write fails.
    public void Install(SessionState session, NativeSyncJournal? journal) {
        ArgumentNullException.ThrowIfNull(session);
        lock (writing) {
            RequireOpen();
            if (ledger.Session is not null) throw new InvalidOperationException("The file already holds a session.");
            WriteSession(session, journal);
        }
    }

    /// Hands the worker the device records to save behind, at the next file
    /// revision. The newest records replace any that are still pending.
    public void EnqueueDevice(DeviceRecords records) {
        ArgumentNullException.ThrowIfNull(records);
        lock (queue) {
            if (stopping) return;
            pendingDevice = Unwritten<DeviceRecords>.Replacing(pendingDevice, records, ++fileRevision);
            WriteWithin(Durability.WriteBehind.Delay);
        }
    }

    /// Writes the cloud transport's state, when `record` holds one, and the
    /// change of its server fields, with `adoption`'s marker when it is one,
    /// in one transaction before returning. Throws `StorageException` and
    /// leaves the file as it was when the write fails.
    public void SaveCloudTransport(CloudTransportRecord? record, CloudFieldWrite? fields, DeviceAdoption? adoption) {
        lock (writing) {
            RequireOpen();
            var store = library.Device;
            store.InTransaction(() => {
                if (record is not null) store.WriteCloudTransport(record);
                if (fields is not null) store.WriteCloudFields(fields.Clearing, fields.Updated, fields.Removed);
                if (adoption is not null) store.MarkAdopted(adoption);
            });
            if (record is not null) writtenTransport = record;
        }
    }

    /// The server fields the device store keeps of `names`. Throws
    /// `StorageException` when they cannot be read.
    public IReadOnlyList<CloudRecordFields> CloudFields(IReadOnlyList<string> names) {
        ArgumentNullException.ThrowIfNull(names);
        lock (writing) {
            RequireOpen();
            return library.Device.ReadCloudFields(names);
        }
    }

    /// Writes the device records before returning, in place of every record
    /// handed to the worker before them: the caller reads and saves them under
    /// the device lock, so they are the newest. Throws `StorageException` and
    /// leaves the file as it was when the write fails.
    public void SaveDevice(DeviceRecords records) {
        ArgumentNullException.ThrowIfNull(records);
        Saved? saved;
        lock (writing) {
            RequireOpen();
            WriteDevice(records);
            var failure = WriteManagedSpace();
            lock (queue) {
                pendingDevice = null;
                NoteManagedSpace(failure, fileRevision);
                saved = Advance();
            }
        }
        Announce(saved);
    }

    /// Has the worker save what is unwritten now instead of after its delay,
    /// for a caller about to wait until it is on disk. That includes what a
    /// failed write left unwritten, which nothing else would retry until the
    /// next edit; the retry's `Saved` or `StorageFailed` releases the caller.
    /// What follows waits no longer than a person's edit for a while, since
    /// the process may be about to stop.
    public void Expedite() {
        lock (queue) {
            OweConfirmed();
            mayStopUntil = Environment.TickCount64 + (long)Durability.Deferred.Delay.TotalMilliseconds;
            if (pending is null && pendingDevice is null && pendingJournal is null && managedSince is null) return;
            WriteWithin(TimeSpan.Zero);
        }
    }

    /// Makes the journal that waits with the cloud's word unwritten, at the
    /// next file revision, so the worker's next write takes it and a caller can
    /// wait for it. The caller holds the queue lock.
    private void OweConfirmed() {
        if (confirmed is not { } held) return;
        pendingJournal = Unwritten<NativeSyncJournal>.Replacing(pendingJournal, held.Journal, ++fileRevision);
        confirmed = null;
    }

    /// How long the worker may leave what must be on disk by `durability`
    /// unwritten. The caller holds the queue lock.
    private TimeSpan Wait(Durability durability) =>
        Environment.TickCount64 < mayStopUntil && durability.Delay > Durability.WriteBehind.Delay ? Durability.WriteBehind.Delay : durability.Delay;

    /// Has the worker write everything unwritten within `delay`, or sooner when
    /// it already must. The caller holds the queue lock.
    private void WriteWithin(TimeSpan delay) {
        long latest = Environment.TickCount64 + (long)delay.TotalMilliseconds;
        if (due <= latest) return;
        due = latest;
        Monitor.Pulse(queue);
    }

    /// Waits until everything unwritten must be written, and takes the request
    /// to write it. Answers false once the file is closing, which writes what
    /// is left itself. The caller holds the queue lock, which waiting releases.
    private bool AwaitDue() {
        while (!stopping) {
            long now = Environment.TickCount64;
            if (confirmed?.Latest <= now) {
                OweConfirmed();
                WriteWithin(TimeSpan.Zero);
            }
            if (due <= now || copyDue <= now || logsDue <= now) {
                if (due <= now) due = null;
                return true;
            }
            if (new[] { due, confirmed?.Latest, copyDue, logsDue }.Min() is { } latest) Monitor.Wait(queue, TimeSpan.FromMilliseconds(latest - now));
            else Monitor.Wait(queue);
        }
        return false;
    }

    private void Run() {
        while (true) {
            lock (queue) {
                if (!AwaitDue()) return;
            }
            Announce(WriteBehindBatch());
            RefreshOlderCopy();
            EmptyLogs();
        }
    }

    /// Saves the newest pending session revision with the journal that waited,
    /// then the newest device records. A failure is published, and what is not
    /// on disk stays pending for the next attempt.
    private Change? WriteBehindBatch() {
        try {
            lock (writing) {
                RequireOpen();
                Unwritten<(SessionState Session, ulong Revision)>? owedSession = null;
                Unwritten<DeviceRecords>? owedDevice = null;
                Unwritten<NativeSyncJournal>? owedJournal = null;
                bool owesManaged;
                lock (queue) {
                    owesManaged = managedSince is not null;
                    if (pending is { } next && next.Value.Revision > writtenRevision) owedSession = next;
                    owedDevice = pendingDevice;
                    owedJournal = pendingJournal;
                }
                if (owedSession is null && owedDevice is null && owedJournal is null && !owesManaged) return null;
                if (owedSession is not null || owedJournal is not null) WriteSession(owedSession?.Value.Session, owedJournal?.Value);
                if (owedSession is not null) writtenRevision = owedSession.Value.Revision;
                lock (queue) {
                    if (owedSession is not null) pending = pending?.After(owedSession.Revision);
                    if (owedJournal is not null) pendingJournal = pendingJournal?.After(owedJournal.Revision);
                }
                // Windows name tabs, so they are saved after the session that holds those.
                if (owedDevice is not null) WriteDevice(owedDevice.Value);
                var failure = WriteManagedSpace();
                lock (queue) {
                    if (owedDevice is not null) pendingDevice = pendingDevice?.After(owedDevice.Revision);
                    managedSince = failure is null ? null : new[] { managedSince, owedSession?.Since, owedDevice?.Since }.Min();
                    return failure is null ? Advance() : new StorageFailed(failure.Reason);
                }
            }
        } catch (Exception error) {
            return new StorageFailed(error is StorageException storage ? storage.Reason : StorageFailure.Unavailable);
        }
    }

    /// Makes one save under the writer lock: `session` or, without
    /// one, the newest pending revision, and `journal`, which holds what any
    /// journal that waited does. A durable `session` takes the next file
    /// revision once it is written. Answers `Saved` when the file now holds a
    /// newer file revision.
    private Saved? Write(SessionState? session, ulong revision, NativeSyncJournal? journal) {
        lock (writing) {
            RequireOpen();
            Unwritten<(SessionState Session, ulong Revision)>? owed = null;
            if (session is null) {
                lock (queue) {
                    if (pending is { } next && next.Value.Revision > writtenRevision) {
                        owed = next;
                        (session, revision) = next.Value;
                    }
                }
            } else if (revision <= writtenRevision) {
                throw new InvalidOperationException("A durable save must be newer than the file.");
            }
            if (session is null && journal is null) return null;
            WriteSession(session, journal);
            var failure = WriteManagedSpace();
            if (session is not null) writtenRevision = revision;
            lock (queue) {
                if (journal is not null) {
                    confirmed = null;
                    pendingJournal = null;
                }
                if (owed is not null) {
                    pending = pending?.After(owed.Revision);
                } else if (session is not null) {
                    handedRevision = Math.Max(handedRevision, revision);
                    fileRevision++;
                    if (pending is { } superseded && superseded.Value.Revision <= revision) pending = null;
                }
                NoteManagedSpace(failure, owed?.Since ?? fileRevision);
                return Advance();
            }
        }
    }

    /// `Saved` for the newest file revision up to which everything is on
    /// disk, when `Saved` has not named it yet. The worker has nothing left to
    /// write once that is all of it. The caller holds the queue lock.
    private Saved? Advance() {
        ScheduleOlderCopy();
        var through = WrittenThrough;
        if (through == fileRevision) due = null;
        if (through <= savedRevision) return null;
        savedRevision = through;
        return new Saved(checked((long)through));
    }

    /// Writes the rows of `session` and `journal` that changed, in one save.
    /// The caller holds the writer lock.
    private void WriteSession(SessionState? session, NativeSyncJournal? journal) {
        if (session is not null) session = SplitManagedSpace(session);
        var changes = new LibraryChanges();
        var next = ledger.Holding(session, journal, changes);
        var receipts = session is null ? [] : VaultDeletionReceipts(session);
        foreach (var receipt in receipts) changes.Add(LibraryFile.Spaces, receipt);
        var stamp = olderStamp;
        bool forgets = stamp is not null && ledger.Forgets(next);
        if (forgets && stamp is { Owed: false }) {
            stamp = stamp with { Owed = true };
            changes.Add(LibraryFile.Spaces, stamp.Encode());
        }
        library.Commit(changes);
        if (forgets) forgettingSaves++;
        if (ledger.LeavesBehind(next)) EmptyLogsWithin(RemovalLogsDelay);
        if (session is not null) ForgetCompletedVaultDeletions(session);
        foreach (var receipt in receipts) RecordReceipt(receipt);
        olderStamp = stamp;
        ledger = next;
    }

    /// Writes the parts of `records` that changed. The caller holds the writer lock.
    private void WriteDevice(DeviceRecords records) {
        if (managed is not null) records = managed.Hold(records);
        if (!records.Equals(writtenDevice)) library.Device.InTransaction(() => library.Device.WriteDevice(records, writtenDevice));
        writtenDevice = records;
    }

    private void RequireOpen() {
        if (closed) throw new StorageException(StorageFailure.Unavailable, "The library is closed.");
    }

    private void Announce(Change? change) {
        if (change is not null) announce(change);
    }

    #endregion

    #region Actions - Recovery

    /// Keeps the library as it is now as the last good copy of each of its
    /// files, when it holds both a session and a journal. Recovery restores the
    /// Spaces file after a launch that cannot read it, and a launch mends the
    /// others by itself.
    public void SaveRecoveryCheckpoint() {
        lock (writing) {
            RequireOpen();
            if (ledger is { Session: not null, Journal: not null }) folder.KeepCopies(library);
        }
    }

    /// Leaves the cloud-recovery marker in the library, before the seed that
    /// stands in for an unreadable installed session is written.
    public void RequestCloudRecovery() => folder.RequestCloudRecovery();

    /// Removes the cloud-recovery marker once the transport's state starts
    /// over. A marker that cannot be removed is honoured again next launch,
    /// which pulls everything again and changes nothing else.
    public void ConsumeCloudRecovery() {
        try {
            folder.ConsumeCloudRecovery();
        } catch (IOException) {
        } catch (UnauthorizedAccessException) {
        }
    }

    /// Restores the recovery checkpoint in `directory` while no core has it
    /// open. The checkpoint is validated read-only first, and nothing is
    /// touched until a copy of it is ready: that copy's journal gets a new
    /// device identity, so it never reissues a version it issued after the
    /// checkpoint. What it replaces is preserved in a `Recovery-` directory
    /// beside it, and the restore marker names that directory until the copy is
    /// in place, so an interrupted restore refuses the directory instead of
    /// starting a fresh session. The cloud-recovery marker stays for the
    /// transport. A checkpoint of the Spaces file goes back into the library,
    /// whose other files stay. One an older version kept is a whole session, so
    /// it becomes the session file the next launch moves. Throws `Rejected`.
    public static void Restore(string directory) {
        ArgumentException.ThrowIfNullOrWhiteSpace(directory);
        var folder = new LibraryFolder(directory);
        string checkpoint = Path.Combine(directory, LibraryFolder.RecoveryCheckpointName);
        try {
            if (!File.Exists(checkpoint)) throw new Rejected(new RecoveryCheckpointUnusable(StorageFailure.Unavailable));
            string preserved = folder.PreservedPath();
            if (LibraryFolder.HoldsSpaces(checkpoint)) folder.RestoreSpaces(preserved, Begin);
            else new OlderVersionCopy(directory).Restore(checkpoint, preserved, () => {
                Begin();
                folder.Preserve(preserved);
            });
            File.Delete(RestoreMarker(directory));

            void Begin() => File.WriteAllText(RestoreMarker(directory), preserved);
        } catch (Rejected error) when (error.Rejection is not RecoveryCheckpointUnusable) {
            // A checkpoint no build could have written is as unusable as a damaged one.
            throw new Rejected(new RecoveryCheckpointUnusable(StorageFailure.Damaged));
        } catch (StorageException error) {
            throw new Rejected(new RecoveryCheckpointUnusable(error.Reason));
        } catch (IOException) {
            throw new Rejected(new RecoveryCheckpointUnusable(StorageFailure.Unavailable));
        } catch (UnauthorizedAccessException) {
            throw new Rejected(new RecoveryCheckpointUnusable(StorageFailure.ReadOnly));
        }
    }

    #endregion

    #region Actions - Lifetime

    /// Saves any revision still pending, then closes the library.
    public void Dispose() {
        lock (queue) {
            if (stopping) return;
            stopping = true;
            OweConfirmed();
            Monitor.Pulse(queue);
        }
        worker.Join();
        Announce(WriteBehindBatch());
        LeaveOlderCopy();
        lock (writing) {
            closed = true;
            library.Dispose();
            managed?.Dispose();
        }
    }

    #endregion
}
