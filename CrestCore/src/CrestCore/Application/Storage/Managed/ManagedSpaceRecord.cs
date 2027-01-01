using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Contracts;

namespace CrestCore.Application;

/// What tells of the managed Space outside its folder: random identities and
/// nothing of the account, so a wipe can start and finish while nothing in the
/// folder can be read. It is there from before the folder is made until after
/// everything of the Space is erased. Once it names a `DeletionId`, the Space
/// is only ever erased, never opened. It lies in a folder of its own, which
/// the host keeps out of backups whatever replaces the file, and which goes
/// with it.
internal sealed record ManagedSpaceRecord(Guid SpaceId, Guid ProfileId, Guid? DeletionId = null) {
    #region Types

    private static class Key {
        public const string Space = "space";
        public const string Profile = "profile";
        public const string Deletion = "deletion";
    }

    #endregion

    #region Static Variables

    public const string DirectoryName = "ManagedSpaceRecord";
    public const string FileName = "record.json";
    private const string UnfinishedSuffix = ".partial";

    #endregion

    #region Variables

    /// The deletion under way, which erases the Space's own profile.
    public SpaceDeletionState? Deletion => DeletionId is { } id ? new(id, SpaceId, ProfileId, [ProfileId]) : null;

    #endregion

    #region Actions - The file

    /// The record in `directory`, or null when there is none. Throws an IO
    /// failure or `StorageException` when there is one that can't be read.
    public static ManagedSpaceRecord? Read(string directory) {
        string path = PathIn(directory);
        if (!File.Exists(path)) return null;
        try {
            var value = JsonNode.Parse(File.ReadAllBytes(path))!.AsObject();
            return new(value[Key.Space]!.GetValue<Guid>(), value[Key.Profile]!.GetValue<Guid>(), value[Key.Deletion]?.GetValue<Guid>());
        } catch (Exception error) when (StoredSession.IsUndecodable(error)) {
            throw new StorageException(StorageFailure.Damaged, "The managed Space's record does not decode.");
        }
    }

    /// Writes the record before returning, in one step. Throws an IO failure,
    /// keeping the one that was there.
    public void Write(string directory) {
        var value = new JsonObject { [Key.Space] = SpaceId, [Key.Profile] = ProfileId };
        if (DeletionId is { } deletion) value[Key.Deletion] = deletion;
        string path = PathIn(directory);
        SessionStorage.CreateDirectory(Path.GetDirectoryName(path)!);
        using (var file = new FileStream(path + UnfinishedSuffix, FileMode.Create, FileAccess.Write)) {
            file.Write(Encoding.UTF8.GetBytes(value.ToJsonString()));
            file.Flush(flushToDisk: true);
        }
        File.Move(path + UnfinishedSuffix, path, overwrite: true);
    }

    /// Removes the record, then its folder with what the host noted there.
    /// Throws an IO failure.
    public static void Remove(string directory) {
        File.Delete(PathIn(directory));
        System.IO.Directory.Delete(Path.GetDirectoryName(PathIn(directory))!, recursive: true);
    }

    private static string PathIn(string directory) => Path.Combine(directory, DirectoryName, FileName);

    #endregion
}
