using CrestCore.Contracts;

namespace CrestCore.Application;

/// One of the files the library is split into. Each file that syncs holds its
/// own sync records beside the entries they describe, so what one file loses
/// never reads as a deletion of what another still holds.
internal sealed class LibraryFile {
    #region Static Variables

    /// The Spaces with their folders, splits and tabs, the app's synced
    /// preferences, Space deletions under way, and what the journal keeps
    /// beside its records. Its save decides an action that changes several
    /// files; see `Library`.
    public static readonly LibraryFile Spaces = new(name: "spaces", holdsSession: true);

    /// The visits of every Space.
    public static readonly LibraryFile History = new(name: "history", holdsSession: true);

    /// The closed tabs of every Space.
    public static readonly LibraryFile Archive = new(name: "archive", holdsSession: true);

    /// This device's windows and choices, and the cloud transport's state,
    /// which never sync.
    public static readonly LibraryFile Device = new(name: "device", holdsSession: false);

    public static IReadOnlyList<LibraryFile> All { get; } = [Spaces, History, Archive, Device];

    /// The files an action's save is handed over to once the Spaces file holds it.
    public static IReadOnlyList<LibraryFile> HandedOver { get; } = [History, Archive];

    #endregion

    #region Variables

    /// How the store spells the file.
    public string Name { get; }

    public string FileName => Name + ".sqlite";

    /// The file holds part of the session and its journal, as `library_entry`
    /// rows; the other holds the device store's tables.
    public bool HoldsSession { get; }

    #endregion

    #region Constructors

    private LibraryFile(string name, bool holdsSession) {
        Name = name;
        HoldsSession = holdsSession;
    }

    #endregion

    #region Actions - Lookup

    public static LibraryFile? Named(string name) => All.FirstOrDefault(file => file.Name == name);

    /// The file that holds the sync record `name` names, beside what it describes.
    public static LibraryFile HoldingRecord(string name) =>
        name.StartsWith(SyncRecordKind.History.RecordPrefix, StringComparison.Ordinal) ? History
            : name.StartsWith(SyncRecordKind.Archive.RecordPrefix, StringComparison.Ordinal) ? Archive : Spaces;

    #endregion
}
