using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Where the managed account's Space is kept: `ManagedSpace`, a folder of its
/// own in the host's storage directory, which the device's management can
/// protect and wipe as a whole. In it is a library of the same format as the
/// one every other Space shares, recovery copies included, and beside that
/// what the host keeps of the Space, such as its downloads. Nothing of the
/// Space is written anywhere else but its identities; see
/// `ManagedSpaceRecord`. Its owner, `SessionStorage`, serializes every call.
///
/// What can't be read now, as while the device is locked or its management
/// says no, is neither empty nor gone: opening it is refused and touches
/// nothing. Erasing works all the same, since it reads nothing.
internal sealed class ManagedSpaceStore : IDisposable {
    #region Static Variables

    public const string DirectoryName = "ManagedSpace";

    /// The row that says where the Space stands among the others.
    private static readonly LibraryEntryKind PlaceKind = new("managed_place");
    private const string PlaceKey = "place";

    /// How every SQLite file that isn't empty begins.
    private static readonly byte[] SqliteHeader = "SQLite format 3\0"u8.ToArray();

    #endregion

    #region Variables

    private readonly string directory;
    private ManagedSpaceRecord record;
    /// The Space's own library, or null once it is being erased.
    private Library? library;
    private LibraryLedger ledger = LibraryLedger.Empty;
    private int? writtenPlace;
    private DeviceRecords writtenDevice = DeviceRecords.Empty;
    private bool holdsFolder;

    /// The Space as the store is to hold it, which `Write` writes. One being
    /// erased is empty but for its identities and its deletion.
    public ManagedSpacePart Part { get; private set; }

    /// What the device keeps of the Space, such as its site permissions.
    public DeviceRecords Device { get; private set; } = DeviceRecords.Empty;

    /// Whether the session holds the Space, so a save without it says that it went.
    public bool IsInSession { get; private set; }

    /// Whether the Space only waits for everything of it to be erased.
    public bool IsErasing => record.DeletionId is not null;

    /// Whether everything of the Space is erased.
    public bool IsGone { get; private set; }

    #endregion

    #region Constructors

    private ManagedSpaceStore(string directory, ManagedSpaceRecord record, ManagedSpacePart part, Library? library) {
        this.directory = directory;
        this.record = record;
        this.library = library;
        Part = part;
        holdsFolder = true;
    }

    #endregion

    #region Actions - Opening

    /// The Space `directory` keeps, or null when it keeps none, which looks
    /// for one file and nothing else. One whose erasing didn't finish, or
    /// whose library is gone, answers as a Space being deleted, whose folder
    /// went before anything in it was read. Unless `opens`, that is all it
    /// answers, and any other stays as it is, unread. A damaged Spaces file gives way to
    /// its last good copy, or to an empty Space, and is kept beside it. Throws
    /// `Rejected` with `ManagedSpaceUnreadable` when what is there can't be
    /// read now, having changed nothing.
    public static ManagedSpaceStore? Open(string directory, bool opens, WindowButtonsRule buttons, DateTimeOffset now, IIdSource ids) {
        try {
            if (ManagedSpaceRecord.Read(directory) is not { } record) return null;
            if (record.DeletionId is not null || !HoldsLibrary(directory)) return Erasing(directory, record, now, ids);
            if (!opens) return null;
            RequireReadable(System.IO.Directory.GetFiles(Path.Combine(FolderIn(directory), Library.DirectoryName)));
            var folder = new LibraryFolder(FolderIn(directory));
            var library = OpenLibrary(folder, buttons, out var contents);
            try {
                library.TakeOwed();
                var kept = contents.Ledger.Session?.Space(record.SpaceId);
                if (kept is not null) KeepCopies(folder, library);
                // A library that never held the Space, or lost it, starts it over under the same identities.
                var space = kept is null ? Empty(record, now, ids) : new SessionRepair(ids, now).Repaired(kept, 0) with { IsManaged = true };
                var part = new ManagedSpacePart(space, PlaceIn(library) ?? int.MaxValue, contents.Ledger.Session?.DefaultSpaceId == record.SpaceId,
                    Deletion: null);
                var device = ReadDevice(library.Device, buttons);
                var store = new ManagedSpaceStore(directory, record, part, library) {
                    ledger = contents.Ledger,
                    writtenPlace = PlaceIn(library),
                    writtenDevice = device,
                    Device = device
                };
                store.Write();
                return store;
            } catch {
                library.Dispose();
                throw;
            }
        } catch (Exception error) when (error is StorageException or Rejected or IOException or UnauthorizedAccessException) {
            throw new Rejected(new ManagedSpaceUnreadable());
        }
    }

    /// Makes the store of a Space that is new, holding `part`. What an earlier
    /// one left in the folder after its erasing finished goes first. Throws
    /// `StorageException`, leaving nothing of the Space.
    public static ManagedSpaceStore Create(string directory, ManagedSpacePart part, WindowButtonsRule buttons) {
        try {
            if (ManagedSpaceRecord.Read(directory) is not null)
                throw new StorageException(StorageFailure.Unavailable, "The device already keeps a managed Space.");
            RemoveFolder(directory);
            var record = new ManagedSpaceRecord(part.Space.Id, part.Space.OwnProfileId);
            record.Write(directory);
            Library? library = null;
            try {
                SessionStorage.CreateDirectory(FolderIn(directory));
                var folder = new LibraryFolder(FolderIn(directory));
                folder.MakeEmpty();
                library = folder.Open(buttons, out _, out _);
                var store = new ManagedSpaceStore(directory, record, part, library);
                store.Write();
                return store;
            } catch {
                library?.Dispose();
                RemoveFolder(directory);
                ManagedSpaceRecord.Remove(directory);
                throw;
            }
        } catch (Exception error) when (error is Rejected or IOException or UnauthorizedAccessException) {
            throw new StorageException(StorageFailure.Unavailable, "The managed Space's folder can't be made.");
        }
    }

    /// The Space `record` names as one being deleted, whose folder goes now,
    /// or once its erasing finishes when it can't. Throws an IO failure when
    /// the record can't say so.
    public static ManagedSpaceStore Erasing(string directory, ManagedSpaceRecord record, DateTimeOffset now, IIdSource ids) {
        var store = new ManagedSpaceStore(directory, record, new(Empty(record, now, ids), int.MaxValue, OpensLaunches: false, record.Deletion), library: null);
        store.Erase(record.DeletionId ?? ids.Next());
        return store;
    }

    private static string FolderIn(string directory) => Path.Combine(directory, DirectoryName);

    /// Whether the folder holds a library. Listing tells a folder that can't be
    /// read, which throws, from one that isn't there; asking for the library
    /// itself would not.
    private static bool HoldsLibrary(string directory) =>
        System.IO.Directory.EnumerateDirectories(directory, DirectoryName).Any()
            && System.IO.Directory.EnumerateDirectories(FolderIn(directory), Library.DirectoryName).Any();

    /// Throws unless each of `files` can be read now, and each database among
    /// them reads as one: one its protection hides behind other bytes isn't
    /// damaged.
    private static void RequireReadable(IEnumerable<string> files) {
        Span<byte> start = stackalloc byte[SqliteHeader.Length];
        foreach (string path in files) {
            using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            int read = file.ReadAtLeast(start, start.Length, throwOnEndOfStream: false);
            if (read > 0 && path.EndsWith(".sqlite", StringComparison.Ordinal) && !start[..read].SequenceEqual(SqliteHeader))
                throw new StorageException(StorageFailure.Unavailable, "A file of the managed Space can't be read now.");
        }
    }

    /// Opens the library, putting the last good copy of a damaged Spaces file,
    /// or an empty library, in its place.
    private static Library OpenLibrary(LibraryFolder folder, WindowButtonsRule buttons, out LibraryContents contents) {
        try {
            return folder.Open(buttons, out contents, out _);
        } catch (Rejected error) when (IsDamaged(error)) {
            string preserved = folder.PreservedPath(), parent = Path.GetDirectoryName(preserved)!;
            string spaces = Path.Combine(parent, Library.DirectoryName, LibraryFile.Spaces.FileName);
            string[] copies = System.IO.Directory.GetFiles(parent, LibraryFolder.RecoveryCheckpointName);
            RequireReadable(copies);
            SessionStorage.CreateDirectory(preserved);
            foreach (string copy in copies) {
                foreach (string damaged in SessionStorage.WithSidecars(spaces).Where(File.Exists))
                    File.Move(damaged, Path.Combine(preserved, Path.GetFileName(damaged)));
                File.Copy(copy, spaces);
                try {
                    return folder.Open(buttons, out contents, out _);
                } catch (Rejected again) when (IsDamaged(again)) {
                    // The copy is damaged too.
                }
            }
            folder.Preserve(preserved);
            folder.MakeEmpty();
            return folder.Open(buttons, out contents, out _);
        }
    }

    private static bool IsDamaged(Rejected error) => error.Rejection is StorageUnreadable { Reason: var reason } && reason == StorageFailure.Damaged;

    private static void KeepCopies(LibraryFolder folder, Library library) {
        try {
            folder.KeepCopies(library);
        } catch (Exception error) when (error is StorageException or IOException or UnauthorizedAccessException) {
            // The Space opens all the same.
        }
    }

    private static DeviceRecords ReadDevice(SqliteConnection store, WindowButtonsRule buttons) {
        try {
            return store.ReadDevice(buttons);
        } catch (StorageException error) when (error.Reason == StorageFailure.Damaged) {
            return DeviceRecords.Empty;
        }
    }

    private static int? PlaceIn(Library library) => library.Spaces.ReadEntry(PlaceKind, "") is { } data
        ? JsonNode.Parse(data)?[PlaceKey]?.GetValue<int>() : null;

    private static SpaceState Empty(ManagedSpaceRecord record, DateTimeOffset now, IIdSource ids) =>
        SpaceTemplate.Managed.Make(record.SpaceId, record.ProfileId, ids.Next, number: 1, StoredSessionCodec.Stamp(now)) with { IsManaged = true };

    #endregion

    #region Actions - Saving

    /// Takes `part` as what the store is to hold, once it is written.
    public void Hold(ManagedSpacePart part) {
        Part = part;
        IsInSession = true;
    }

    /// The session took the Space in as the store answered it.
    public void Join() => IsInSession = true;

    /// Takes what `records` holds of the Space, and answers the rest, which
    /// names it at most by its identities.
    public DeviceRecords Hold(DeviceRecords records) {
        var (space, profile) = (record.SpaceId, record.ProfileId);
        if (library is not null) Device = records.Of(space, profile);
        return records.Without(space, profile);
    }

    /// Writes what the library doesn't hold yet, and nothing of a Space being
    /// erased. Answers whether that removed something its logs may go on
    /// holding; see `EmptyLogs`. Throws `StorageException`, leaving the rest
    /// for the next time.
    public bool Write() {
        if (library is not { } target) return false;
        var changes = new LibraryChanges();
        var next = ledger.Holding(Part.Alone, journal: null, changes);
        if (writtenPlace != Part.Place)
            changes.Add(LibraryFile.Spaces, LibraryEntry.Only(PlaceKind, LibraryEntry.Encode(new JsonObject { [PlaceKey] = Part.Place })));
        target.Commit(changes);
        bool leavesBehind = ledger.LeavesBehind(next);
        (ledger, writtenPlace) = (next, Part.Place);
        if (Device.Equals(writtenDevice)) return leavesBehind;
        target.Device.InTransaction(() => target.Device.WriteDevice(Device, writtenDevice));
        writtenDevice = Device;
        return leavesBehind;
    }

    /// Empties the library's logs of what saves removed; see
    /// `Library.EmptyLogs`. Throws `StorageException`.
    public void EmptyLogs() => library?.EmptyLogs();

    #endregion

    #region Actions - Erasing

    /// Has the record say that the Space is erased as the deletion
    /// `deletionId`, then removes the folder with everything in it. Throws an
    /// IO failure when the record can't say so, and leaves a folder that can't
    /// go for `Finish`.
    public void Erase(Guid deletionId) {
        if (!IsErasing) {
            var erasing = record with { DeletionId = deletionId };
            erasing.Write(directory);
            record = erasing;
        }
        Part = Part with { Deletion = record.Deletion };
        library?.Dispose();
        library = null;
        if (!holdsFolder) return;
        try {
            RemoveFolder(directory);
            holdsFolder = false;
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
            // The record keeps saying it, so the folder is never opened again.
        }
    }

    /// Forgets the Space, once the host erased what it kept elsewhere: the
    /// folder first, with anything written there meanwhile, then the record.
    /// Throws an IO failure, leaving the record to finish by.
    public void Finish() {
        RemoveFolder(directory);
        ManagedSpaceRecord.Remove(directory);
        IsGone = true;
    }

    private static void RemoveFolder(string directory) {
        if (System.IO.Directory.EnumerateDirectories(directory, DirectoryName).Any())
            System.IO.Directory.Delete(FolderIn(directory), recursive: true);
    }

    #endregion

    #region Actions - Lifetime

    public void Dispose() => library?.Dispose();

    #endregion
}
