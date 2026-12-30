using CrestCore.Contracts;

namespace CrestCore.Application;

/// The folder the core keeps the session in, as one file for the Spaces, one
/// for the visits, one for the closed tabs and one for this device. Its owner
/// serializes every call.
///
/// SQLite saves one file at a time, so an action that changes several is
/// decided by one save in the Spaces file, which also keeps what the others
/// still have to take (`LibraryHandOver`). Each of them takes it right after,
/// noting its number in the same transaction. When the process stops in
/// between, the next launch finishes, and a file never takes one twice. A
/// file takes what it is owed before anything else is written to it.
internal sealed class Library : IDisposable {
    #region Static Variables

    public const string DirectoryName = "Library";

    /// What a library file's `user_version` says, apart from any session file's.
    public const int Version = 2;

    #endregion

    #region Variables

    private readonly string folder;
    private readonly Dictionary<LibraryFile, SqliteConnection> connections = [];

    /// What the Spaces file decided and a file has not taken yet, in order.
    private readonly List<LibraryHandOver> owed;

    /// What every file took and the Spaces file still keeps, until its next save.
    private readonly List<LibraryHandOver> taken = [];

    /// The newest number a hand-over was given.
    private long lastNumber;

    /// The Spaces file, whose transaction may take in what must be decided with it.
    public SqliteConnection Spaces => connections[LibraryFile.Spaces];

    /// The device store.
    public SqliteConnection Device => connections[LibraryFile.Device];

    /// Whether a file has yet to take part of what was saved.
    public bool IsOwed => owed.Count > 0;

    #endregion

    #region Constructors

    /// Opens every file of `folder` to write, whose rows were read.
    internal Library(string folder, IReadOnlyList<LibraryHandOver> handOvers, long lastNumber, IReadOnlyDictionary<LibraryFile, long> takenOver) {
        this.folder = folder;
        this.lastNumber = lastNumber;
        owed = [.. handOvers.Where(handOver => handOver.Number > takenOver.GetValueOrDefault(handOver.File))];
        taken.AddRange(handOvers.Except(owed));
        try {
            foreach (var file in LibraryFile.All) {
                var connection = connections[file] = SqliteConnection.Open(Path.Combine(folder, file.FileName), Sqlite.OpenReadWrite);
                if (!string.Equals(connection.ReadJournalMode(), "wal", StringComparison.OrdinalIgnoreCase)) connection.Execute("PRAGMA journal_mode=WAL");
                connection.Execute("PRAGMA synchronous=FULL");
                connection.OverwriteWhatGoes();
            }
            // An earlier version made the store without the tables added since.
            Device.InTransaction(Device.CreateDeviceTables);
        } catch {
            Dispose();
            throw;
        }
    }

    #endregion

    #region Actions - Saving

    /// Writes `changes` before returning. Throws `StorageException` with every file as it was, unless the Spaces file
    /// already decided: then the changes are saved, and `IsOwed` says that a
    /// file could not take its part yet.
    public void Commit(LibraryChanges changes) {
        if (changes.IsEmpty) return;
        if (changes.Files.Count == 1 && changes.Files.Single() is var alone && alone != LibraryFile.Spaces) {
            Settle(alone);
            connections[alone].InTransaction(() => connections[alone].WriteEntries(changes.In(alone)));
            return;
        }
        LibraryHandOver[] handOvers = [.. LibraryFile.HandedOver.Where(changes.Files.Contains)
            .Select(file => LibraryHandOver.Making(++lastNumber, file, changes.In(file)))];
        Spaces.InTransaction(() => {
            Spaces.RemoveHandOvers(taken);
            Spaces.WriteEntries(changes.In(LibraryFile.Spaces));
            foreach (var handOver in handOvers) Spaces.WriteHandOver(handOver);
        });
        taken.Clear();
        owed.AddRange(handOvers);
        TakeOwed();
    }

    /// Has each file take what it is owed. One that can't stays owed, and
    /// takes it with the next save.
    public void TakeOwed() {
        foreach (var file in LibraryFile.HandedOver) {
            try {
                Settle(file);
            } catch (StorageException) {
                // The Spaces file keeps it.
            }
        }
    }

    private void Settle(LibraryFile file) {
        foreach (var handOver in owed.Where(handOver => handOver.File == file).ToArray()) {
            connections[file].InTransaction(() => connections[file].WriteEntries(handOver.Entries));
            owed.Remove(handOver);
            taken.Add(handOver);
        }
    }

    #endregion

    #region Actions - Removing

    /// Empties each file's WAL, which goes on holding rows a save removed until
    /// later saves happen to write over them. The hand-overs every file took
    /// go first. Throws `StorageException`; the next call does what is left.
    public void EmptyLogs() {
        if (taken.Count > 0) {
            Spaces.InTransaction(() => Spaces.RemoveHandOvers(taken));
            taken.Clear();
        }
        foreach (var connection in connections.Values) connection.Execute("PRAGMA wal_checkpoint(TRUNCATE)");
    }

    #endregion

    #region Actions - Copying

    /// Copies `file` as it is now to `destination`, a new file with no sidecar.
    /// One whose WAL holds nothing, as after a clean quit, is copied as it is,
    /// which avoids SQLite's page-by-page backup.
    public void Copy(LibraryFile file, string destination) {
        string source = Path.Combine(folder, file.FileName);
        if (new FileInfo(source + SessionStorage.WalSuffix) is { Exists: true, Length: > 0 }) connections[file].Backup(destination);
        else File.Copy(source, destination, overwrite: true);
    }

    #endregion

    #region Actions - Lifetime

    /// Forgets the hand-overs every file took, then closes the files.
    public void Dispose() {
        try {
            if (taken.Count > 0) Spaces.InTransaction(() => Spaces.RemoveHandOvers(taken));
        } catch (StorageException) {
            // The next launch knows them by their numbers, and its first save forgets them.
        }
        foreach (var connection in connections.Values) connection.Dispose();
        connections.Clear();
        taken.Clear();
    }

    #endregion
}
