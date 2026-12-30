using CrestCore.Contracts;

namespace CrestCore.Application;

/// Where the library lives in the host's storage directory, and what makes,
/// checks, copies and mends its files while no `Library` has them open:
///
/// - `Library`, the files themselves;
/// - `Library.partial`, the library a move is still making;
/// - `Library.recovery`, each file as a launch last read it whole, but the
///   Spaces file, which is `session.recovery.sqlite` as every release's
///   recovery checkpoint was, so a host tells its age the same way.
internal sealed class LibraryFolder {
    #region Static Variables

    private const string PartialSuffix = ".partial";
    private const string RecoverySuffix = ".recovery";
    private const string PreservedPrefix = "Recovery-";
    private const string TemporaryExtension = ".sqlite";
    private const string CloudRecoveryName = "cloud-recovery";
    public const string RecoveryCheckpointName = "session.recovery.sqlite";

    /// How much the library and its recovery copies take, as a share of the
    /// session file they are made from, which stays.
    private const double SpaceNeeded = 1.4;

    /// How often, and after how long, a rename another program blocks is tried
    /// again, as an antivirus that is looking at the new files does.
    private const int RenameAttempts = 20;
    private static readonly TimeSpan RenamePause = TimeSpan.FromMilliseconds(250);

    #endregion

    #region Variables

    private readonly string directory;
    private readonly string folder;

    public bool Exists => Directory.Exists(folder);

    /// Whether the cloud transport owes a full pull; see `SessionStorage.CloudRecoveryRequested`.
    public bool CloudRecoveryRequested => File.Exists(Path.Combine(folder, CloudRecoveryName));

    #endregion

    #region Constructors

    public LibraryFolder(string directory) {
        this.directory = directory;
        folder = Path.Combine(directory, Library.DirectoryName);
    }

    #endregion

    #region Actions - Making

    /// Makes a library that holds nothing.
    public void MakeEmpty() => Make(new LibraryChanges(), older: null, check: _ => { });

    /// Moves the session file at `older`, which held `stored` and `receipts`,
    /// into a new library. The session file is only read. Everything it held
    /// is read back from the new files and compared before the library's
    /// folder takes its name, which either happens or does not. The library
    /// goes on under a device identity of its own, so the session file and the
    /// older versions that open it keep theirs. Throws `StorageException` or
    /// `Rejected`, leaving no library.
    public void Move(string older, StoredSession stored, IReadOnlyDictionary<string, byte[]> receipts, OlderVersionStamp stamp) {
        RequireSpace(older);
        var changes = new LibraryChanges();
        LibraryLedger.Empty.Holding(stored.Session, stored.Journal, changes, stored.SyncedFieldsVersion);
        foreach (var (part, data) in receipts)
            changes.Add(LibraryFile.Spaces, new(LibraryEntryKind.Receipt, "", part, Place: 0, Uploads: false, data));
        changes.Add(LibraryFile.Spaces, stamp.Encode());
        Make(changes, older, moved => {
            if (!Same(stored, moved)) throw new StorageException(StorageFailure.Unavailable, "The library does not hold what the session file does.");
        });
    }

    /// Removes the library, which holds no session, for another to take its place.
    public void Discard() {
        string partial = folder + PartialSuffix;
        if (Directory.Exists(partial)) Directory.Delete(partial, recursive: true);
        Directory.Move(folder, partial);
        Directory.Delete(partial, recursive: true);
    }

    /// Writes `changes` into new files, with the device store of the session
    /// file at `older` when there is one, has `check` see what they hold, and
    /// puts them in place.
    private void Make(LibraryChanges changes, string? older, Action<LibraryContents> check) {
        string partial = folder + PartialSuffix;
        if (Directory.Exists(partial)) Directory.Delete(partial, recursive: true);
        SessionStorage.CreateDirectory(partial);
        foreach (var file in LibraryFile.All) MakeFile(partial, file, changes.In(file), older);
        var made = LibraryContents.Decode([.. LibraryFile.All.Where(file => file.HoldsSession)
            .SelectMany(file => ReadWhole(Path.Combine(partial, file.FileName))!.Value.Entries)]);
        check(made);
        if (made.Ledger.Journal is { } journal) {
            var own = new LibraryChanges();
            journal.Recovered(Guid.NewGuid()).Write(own, journal);
            using var connection = SqliteConnection.Open(Path.Combine(partial, LibraryFile.Spaces.FileName), Sqlite.OpenReadWrite);
            connection.OverwriteWhatGoes();
            connection.InTransaction(() => connection.WriteEntries(own.In(LibraryFile.Spaces)));
        }
        if (File.Exists(Path.Combine(directory, OlderVersionCopy.FileName) + OlderVersionCopy.CloudRecoverySuffix))
            File.WriteAllBytes(Path.Combine(partial, CloudRecoveryName), []);
        Rename(partial);
    }

    /// Makes `file` in the folder at `parent`, holding `entries`, or this
    /// device's holding the device store of the session file at `older`.
    private static void MakeFile(string parent, LibraryFile file, IReadOnlyList<LibraryEntry> entries, string? older = null) {
        using var connection = SqliteConnection.Open(Path.Combine(parent, file.FileName), Sqlite.OpenReadWrite | Sqlite.OpenCreate | Sqlite.OpenUri);
        connection.OverwriteWhatGoes();
        connection.Execute("PRAGMA synchronous=FULL");
        if (!file.HoldsSession && older is not null) connection.CopyDeviceStore(older);
        connection.InTransaction(() => {
            if (file.HoldsSession) {
                connection.CreateLibraryTables();
                connection.WriteEntries(entries);
            } else connection.CreateDeviceTables();
            connection.Execute($"PRAGMA user_version={Library.Version}");
        });
    }

    private void Rename(string partial) {
        for (int attempt = 1; ; attempt++) {
            try {
                Directory.Move(partial, folder);
                return;
            } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
                if (!OperatingSystem.IsWindows() || attempt == RenameAttempts) throw;
                Thread.Sleep(RenamePause);
            }
        }
    }

    /// Throws `Rejected` with `StorageNeedsSpace` when the disk has no room to
    /// move the session file at `older`.
    private static void RequireSpace(string older) {
        long needed = (long)(SessionStorage.WithSidecars(older).Select(path => new FileInfo(path)).Where(file => file.Exists).Sum(file => file.Length)
            * SpaceNeeded);
        long available;
        try {
            available = new DriveInfo(Path.GetFullPath(older)).AvailableFreeSpace;
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException) {
            // A volume that doesn't say how much is free still answers a write it has no room for.
            return;
        }
        if (available < needed) throw new Rejected(new StorageNeedsSpace(needed));
    }

    /// Whether the library's files make the same session and journal, to the
    /// byte, as `stored`, whose synced fields they name too.
    private static bool Same(StoredSession stored, LibraryContents moved) =>
        moved.SyncedFieldsVersion == (stored.Session is null ? 0 : stored.SyncedFieldsVersion)
        && (stored.Session is null ? moved.Ledger.Session is null : moved.Ledger.Session is { } session
            && LibraryEntry.Encode(StoredSessionCodec.Encode(stored.Session)).AsSpan().SequenceEqual(LibraryEntry.Encode(StoredSessionCodec.Encode(session))))
        && (stored.Journal is null ? moved.Ledger.Journal is null : moved.Ledger.Journal is { } journal
            && stored.Journal.Read().AsSpan().SequenceEqual(journal.Read()));

    #endregion

    #region Actions - Opening

    /// Opens the library, answering what it held. A file of visits, of closed
    /// tabs or of this device that is missing or damaged gives way to its last
    /// good copy, or to an empty one, and is named in `mended`. What it no
    /// longer holds never counts as deleted, since its sync records went with
    /// it. Throws `Rejected` when the Spaces file can't be used, and
    /// `StorageException` when a file can't be opened now but may be fine.
    public Library Open(WindowButtonsRule buttons, out LibraryContents contents, out IReadOnlyList<LibraryFile> mended) {
        var repaired = new List<LibraryFile>();
        if (ReadWhole(PathOf(LibraryFile.Spaces)) is not { } spaces) throw new Rejected(new StorageUnreadable(StorageFailure.Damaged));
        var files = LibraryFile.HandedOver.ToDictionary(file => file, file => ReadWhole(PathOf(file))?.Entries);
        if (files.Values.Contains(null) || Decoded(files.Keys) is not { } whole) {
            if (Decoded([]) is null) throw new Rejected(new StorageUnreadable(StorageFailure.Damaged));
            foreach (var file in LibraryFile.HandedOver.Where(file => files[file] is null || Decoded([file]) is null)) {
                SetAside(file);
                files[file] = ReadWhole(RecoveryPathOf(file))?.Entries;
                if (files[file] is not null && Decoded([file]) is not null) File.Copy(RecoveryPathOf(file), PathOf(file));
                else {
                    MakeFile(folder, file, []);
                    files[file] = [];
                }
                repaired.Add(file);
            }
            whole = Decoded(files.Keys) ?? throw new Rejected(new StorageUnreadable(StorageFailure.Damaged));
        }
        if (!HoldsDevice(PathOf(LibraryFile.Device), buttons)) {
            SetAside(LibraryFile.Device);
            if (HoldsDevice(RecoveryPathOf(LibraryFile.Device), buttons)) File.Copy(RecoveryPathOf(LibraryFile.Device), PathOf(LibraryFile.Device));
            else MakeFile(folder, LibraryFile.Device, []);
            repaired.Add(LibraryFile.Device);
        }
        contents = whole;
        mended = repaired;
        var takenOver = files.ToDictionary(file => file.Key, file => TakenOver(file.Value!));
        return new(folder, spaces.HandOvers, spaces.HandOvers.Select(handOver => handOver.Number).Concat(takenOver.Values).Max(), takenOver);

        // What the Spaces file and `read` hold together, with what they were owed, or null when it does not decode.
        LibraryContents? Decoded(IReadOnlyCollection<LibraryFile> read) {
            var rows = new Dictionary<(string Kind, string Space, string Key), LibraryEntry>();
            foreach (var entry in spaces.Entries.Concat(read.SelectMany(file => files[file]!.Concat(spaces.HandOvers
                .Where(handOver => handOver.File == file && handOver.Number > TakenOver(files[file]!)).SelectMany(handOver => handOver.Entries))))) {
                // Each file keeps a clock of its own.
                var row = (entry.Kind.Name, entry.Space, entry.Kind == LibraryEntryKind.Clock ? rows.Count.ToString(System.Globalization.CultureInfo.InvariantCulture) : entry.Key);
                if (entry.Data is null) rows.Remove(row);
                else rows[row] = entry;
            }
            try {
                return LibraryContents.Decode([.. rows.Values]);
            } catch (Exception error) when (StoredSession.IsUndecodable(error)) {
                return null;
            }
        }
    }

    private static long TakenOver(IReadOnlyList<LibraryEntry> entries) =>
        entries.FirstOrDefault(entry => entry.Kind == LibraryEntryKind.TakenOver)?.Place ?? 0;

    /// Every row and hand-over the file at `path` holds, or null when it is
    /// missing or damaged. Throws `Rejected` when a newer version wrote it,
    /// and `StorageException` when it can't be read now but may be fine.
    private static (List<LibraryEntry> Entries, List<LibraryHandOver> HandOvers)? ReadWhole(string path) => Reading<(List<LibraryEntry>, List<LibraryHandOver>)?>(
        path, connection => (connection.ReadEntries(), connection.ReadHandOvers()));

    /// Whether the file at `path` keeps this device's records. One without a
    /// table a later version added, which opening the library makes, still
    /// does, and so does one whose records this version can't make out: launch
    /// goes on without them, and the next write replaces them.
    private static bool HoldsDevice(string path, WindowButtonsRule buttons) => Reading(path, connection => {
        try {
            _ = connection.ReadDevice(buttons);
        } catch (StorageException error) when (error.Reason != StorageFailure.Damaged) {
        }
        return true;
    });

    private static T? Reading<T>(string path, Func<SqliteConnection, T> read) {
        if (!File.Exists(path)) return default;
        try {
            using var connection = SqliteConnection.OpenStored(path);
            int version = connection.ReadUserVersion();
            if (version > Library.Version) throw new Rejected(new StorageFromNewerApp());
            return version == Library.Version ? read(connection) : default;
        } catch (StorageException error) when (error.Reason == StorageFailure.Damaged) {
            return default;
        }
    }

    private string PathOf(LibraryFile file) => Path.Combine(folder, file.FileName);

    /// Where the last good copy of `file` is.
    private string RecoveryPathOf(LibraryFile file) => file == LibraryFile.Spaces ? Path.Combine(directory, RecoveryCheckpointName)
        : Path.Combine(folder + RecoverySuffix, file.FileName);

    #endregion

    #region Actions - Recovery

    /// Keeps each file of the open `library` as it is now as its last good
    /// copy. Throws `StorageException` or an IO failure, keeping the copies it
    /// had not come to.
    public void KeepCopies(Library library) {
        SessionStorage.CreateDirectory(folder + RecoverySuffix);
        // The Spaces file goes last: its age is what the recovery screen tells.
        foreach (var file in LibraryFile.All.Reverse()) {
            string temporary = Path.Combine(directory, Guid.NewGuid().ToString("D").ToUpperInvariant() + TemporaryExtension);
            try {
                library.Copy(file, temporary);
                File.SetLastWriteTimeUtc(temporary, DateTime.UtcNow);
                File.Move(temporary, RecoveryPathOf(file), overwrite: true);
            } finally {
                foreach (string left in SessionStorage.WithSidecars(temporary)) File.Delete(left);
            }
        }
    }

    /// Whether the recovery checkpoint is a Spaces file, not a whole session
    /// an older version kept. Throws `StorageException` when it can't be read.
    public static bool HoldsSpaces(string checkpoint) {
        using var connection = SqliteConnection.OpenStored(checkpoint);
        return connection.ReadUserVersion() >= Library.Version;
    }

    /// Puts the last good copy of the Spaces file in place while no core has
    /// the library open, under a new device identity, and asks for a full pull.
    /// The copy is checked first. Each file it replaces is moved into
    /// `preserved`. Throws `Rejected`, `StorageException` or an IO failure.
    public void RestoreSpaces(string preserved, Action begin) {
        string checkpoint = RecoveryPathOf(LibraryFile.Spaces);
        if (ReadWhole(checkpoint) is not { } spaces || Holding(spaces.Entries) is not { Ledger: { Session: not null, Journal: { } journal } })
            throw new Rejected(new RecoveryCheckpointUnusable(StorageFailure.Damaged));
        string candidate = Path.Combine(directory, Guid.NewGuid().ToString("D").ToUpperInvariant() + TemporaryExtension);
        try {
            File.Copy(checkpoint, candidate);
            var own = new LibraryChanges();
            journal.Recovered(Guid.NewGuid()).Write(own, journal);
            using (var copy = SqliteConnection.Open(candidate, Sqlite.OpenReadWrite)) {
                copy.Execute("PRAGMA journal_mode=DELETE");
                copy.InTransaction(() => copy.WriteEntries(own.In(LibraryFile.Spaces)));
            }
            SessionStorage.CreateDirectory(preserved);
            foreach (string file in SessionStorage.WithSidecars(PathOf(LibraryFile.Spaces)).Where(File.Exists))
                File.Copy(file, Path.Combine(preserved, Path.GetFileName(file)));
            begin();
            SessionStorage.CreateDirectory(folder);
            RequestCloudRecovery();
            foreach (string sidecar in SessionStorage.WithSidecars(PathOf(LibraryFile.Spaces)).Skip(1)) File.Delete(sidecar);
            File.Move(candidate, PathOf(LibraryFile.Spaces), overwrite: true);
        } finally {
            foreach (string left in SessionStorage.WithSidecars(candidate)) File.Delete(left);
        }
    }

    private static LibraryContents? Holding(IReadOnlyList<LibraryEntry> entries) {
        try {
            return LibraryContents.Decode(entries);
        } catch (Exception error) when (StoredSession.IsUndecodable(error)) {
            return null;
        }
    }

    /// Moves the whole library into `preserved`, so the next launch makes a
    /// new one from the session file beside it.
    public void Preserve(string preserved) {
        if (Exists) Directory.Move(folder, Path.Combine(preserved, Library.DirectoryName));
    }

    /// A new folder's path, for what a restore or a mended file replaces.
    public string PreservedPath() => Path.Combine(directory, PreservedPrefix + Guid.NewGuid().ToString("D").ToUpperInvariant());

    private void SetAside(LibraryFile file) {
        string[] damaged = [.. SessionStorage.WithSidecars(PathOf(file)).Where(File.Exists)];
        if (damaged.Length == 0) return;
        string preserved = PreservedPath();
        SessionStorage.CreateDirectory(preserved);
        foreach (string part in damaged) File.Move(part, Path.Combine(preserved, Path.GetFileName(part)));
    }

    /// Leaves the marker that asks the cloud transport for a full pull.
    public void RequestCloudRecovery() => File.WriteAllBytes(Path.Combine(folder, CloudRecoveryName), []);

    public void ConsumeCloudRecovery() => File.Delete(Path.Combine(folder, CloudRecoveryName));

    #endregion
}
