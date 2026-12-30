using System.Buffers;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace CrestCore.Application;

/// What one row of a library file is about, as `library_entry.kind` spells it.
internal sealed record LibraryEntryKind(string Name) {
    #region Static Variables

    /// The session's own members: its preferences, its default Space and the
    /// Space deletions under way.
    public static readonly LibraryEntryKind Session = new("session");

    /// What the journal keeps beside its records: this device's identity and
    /// what the person chose to sync.
    public static readonly LibraryEntryKind Journal = new("journal");

    /// The newest logical clock the file's records were written at. The
    /// journal goes on from the highest any file holds.
    public static readonly LibraryEntryKind Clock = new("clock");

    /// A sync record, by its name in the journal.
    public static readonly LibraryEntryKind Record = new("record");

    /// A login vault's deletion receipt; see `VaultDeletionReceipt`.
    public static readonly LibraryEntryKind Receipt = new("receipt");

    /// The newest hand-over the file took, in `Place`.
    public static readonly LibraryEntryKind TakenOver = new("taken_over");

    /// What the copy for older versions held when it was written; see
    /// `OlderVersionCopy`.
    public static readonly LibraryEntryKind OlderCopy = new("older_copy");

    #endregion
}

/// One row of a library file: a Space, a tab, a visit, a sync record. `Space`
/// is the key of the Space it belongs to, empty for a row that belongs to
/// none, and `Place` orders the rows of one list. `Uploads` marks a sync
/// record that waits to upload. A row without `Data` stands for its removal.
internal sealed record LibraryEntry(LibraryEntryKind Kind, string Space, string Key, long Place, bool Uploads, byte[]? Data) {
    #region Constructors

    /// The one row of `kind` a file holds.
    public static LibraryEntry Only(LibraryEntryKind kind, byte[] data, long place = 0) => new(kind, "", "", place, Uploads: false, data);

    public static LibraryEntry Removed(LibraryEntryKind kind, string space, string key) => new(kind, space, key, Place: 0, Uploads: false, Data: null);

    #endregion

    #region Actions - Encoding

    /// `value` as a row stores it.
    public static byte[] Encode(JsonNode value) {
        var buffer = new ArrayBufferWriter<byte>(512);
        using (var writer = new Utf8JsonWriter(buffer)) value.WriteTo(writer);
        return buffer.WrittenSpan.ToArray();
    }

    public JsonObject Decode() => JsonNode.Parse(Data, documentOptions: JsonDepth.Session.Options)!.AsObject();

    #endregion
}

/// What one save changes in the library, by file.
internal sealed class LibraryChanges {
    #region Variables

    private readonly Dictionary<LibraryFile, List<LibraryEntry>> files = [];

    /// The files the save changes.
    public IReadOnlyCollection<LibraryFile> Files => files.Keys;

    public bool IsEmpty => files.Count == 0;

    #endregion

    #region Actions - Reading

    public IReadOnlyList<LibraryEntry> In(LibraryFile file) => files.GetValueOrDefault(file) ?? [];

    #endregion

    #region Mutators

    public void Add(LibraryFile file, LibraryEntry entry) {
        if (!files.TryGetValue(file, out var entries)) files[file] = entries = [];
        entries.Add(entry);
    }

    #endregion
}
