using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class SqliteConnection {
    #region Static Variables

    private const string EntryColumns = "kind, space, key, place, uploads, data";

    #endregion

    #region Actions - Library

    /// Creates the tables a library file keeps its rows in. `hand_over` is
    /// used by the Spaces file alone.
    public void CreateLibraryTables() {
        Execute("CREATE TABLE IF NOT EXISTS library_entry (kind TEXT NOT NULL, space TEXT NOT NULL, key TEXT NOT NULL, "
            + "place INTEGER NOT NULL, uploads INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY (kind, space, key))");
        Execute("CREATE TABLE IF NOT EXISTS hand_over (number INTEGER NOT NULL, step INTEGER NOT NULL, file TEXT NOT NULL, "
            + "kind TEXT NOT NULL, space TEXT NOT NULL, key TEXT NOT NULL, place INTEGER NOT NULL, uploads INTEGER NOT NULL, data BLOB, "
            + "PRIMARY KEY (number, step))");
    }

    /// Every row the library file holds, each list in its order.
    public List<LibraryEntry> ReadEntries() {
        var entries = new List<LibraryEntry>();
        Rows($"SELECT {EntryColumns} FROM library_entry ORDER BY kind, space, place", statement => entries.Add(Entry(statement, 0)));
        return entries;
    }

    /// The bytes of one row that belongs to no Space, or null.
    public byte[]? ReadEntry(LibraryEntryKind kind, string key) {
        byte[]? found = null;
        Query("SELECT data FROM library_entry WHERE kind=? AND space='' AND key=?", statement => {
            Bind(statement, 1, kind.Name);
            Bind(statement, 2, key);
            int result = Sqlite.sqlite3_step(statement);
            if (result == Sqlite.Row) found = Sqlite.ColumnBlob(statement, 0);
            else if (result != Sqlite.Done) throw Failure(result);
            return result;
        });
        return found;
    }

    /// Writes each row of `entries` over the one the file holds, or removes
    /// it. The caller runs it inside a transaction.
    public void WriteEntries(IReadOnlyList<LibraryEntry> entries) {
        Each("INSERT INTO library_entry(" + EntryColumns + ") VALUES(?,?,?,?,?,?) ON CONFLICT(kind, space, key) DO UPDATE SET "
            + "place=excluded.place, uploads=excluded.uploads, data=excluded.data", entries.Where(entry => entry.Data is not null),
            (statement, entry) => BindEntry(statement, 1, entry));
        Each("DELETE FROM library_entry WHERE kind=? AND space=? AND key=?", entries.Where(entry => entry.Data is null), (statement, entry) => {
            Bind(statement, 1, entry.Kind.Name);
            Bind(statement, 2, entry.Space);
            Bind(statement, 3, entry.Key);
        });
    }

    /// The hand-overs the Spaces file still holds, in the order they were made.
    public List<LibraryHandOver> ReadHandOvers() {
        var steps = new List<(long Number, string File, LibraryEntry Entry)>();
        Rows($"SELECT number, file, {EntryColumns} FROM hand_over ORDER BY number, step", statement =>
            steps.Add((Sqlite.sqlite3_column_int64(statement, 0), Sqlite.ColumnText(statement, 1), Entry(statement, 2))));
        return [.. steps.GroupBy(step => step.Number).Select(steps => new LibraryHandOver(steps.Key,
            LibraryFile.Named(steps.First().File) ?? throw new StorageException(StorageFailure.Damaged, "A hand-over names no file."),
            [.. steps.Select(step => step.Entry)]))];
    }

    /// Keeps `handOver` until its file took it. The caller runs it inside the
    /// transaction that decides the action.
    public void WriteHandOver(LibraryHandOver handOver) {
        int step = 0;
        Each($"INSERT INTO hand_over(number, step, file, {EntryColumns}) VALUES(?,?,?,?,?,?,?,?,?)", handOver.Entries, (statement, entry) => {
            Checked(Sqlite.sqlite3_bind_int64(statement, 1, handOver.Number));
            Checked(Sqlite.sqlite3_bind_int64(statement, 2, step++));
            Bind(statement, 3, handOver.File.Name);
            BindEntry(statement, 4, entry);
        });
    }

    public void RemoveHandOvers(IEnumerable<LibraryHandOver> handOvers) => Each("DELETE FROM hand_over WHERE number=?", handOvers,
        (statement, handOver) => Checked(Sqlite.sqlite3_bind_int64(statement, 1, handOver.Number)));

    private static LibraryEntry Entry(nint statement, int column) => new(new(Sqlite.ColumnText(statement, column)),
        Sqlite.ColumnText(statement, column + 1), Sqlite.ColumnText(statement, column + 2), Sqlite.sqlite3_column_int64(statement, column + 3),
        Sqlite.sqlite3_column_int64(statement, column + 4) != 0,
        Sqlite.ColumnIsNull(statement, column + 5) ? null : Sqlite.ColumnBlob(statement, column + 5));

    private void BindEntry(nint statement, int index, LibraryEntry entry) {
        Bind(statement, index, entry.Kind.Name);
        Bind(statement, index + 1, entry.Space);
        Bind(statement, index + 2, entry.Key);
        Checked(Sqlite.sqlite3_bind_int64(statement, index + 3, entry.Place));
        Checked(Sqlite.sqlite3_bind_int64(statement, index + 4, entry.Uploads ? 1 : 0));
        Checked(entry.Data is { } data ? Sqlite.BindBlob(statement, index + 5, data) : Sqlite.BindNull(statement, index + 5));
    }

    /// Runs `sql` once for each of `items`, bound by `bind`.
    private void Each<T>(string sql, IEnumerable<T> items, Action<nint, T> bind) => Query(sql, statement => {
        foreach (var item in items) {
            bind(statement, item);
            int result = Sqlite.sqlite3_step(statement);
            if (result != Sqlite.Done) throw Failure(result);
            Checked(Sqlite.sqlite3_reset(statement));
        }
        return Sqlite.Done;
    });

    #endregion
}
