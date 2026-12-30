using CrestCore.Application;

namespace CrestCore.Tests;

/// A new directory the test owns, removed with everything in it.
internal sealed class StorageDirectory : IDisposable {
    public string Path { get; } = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "crest-storage-" + Guid.NewGuid().ToString("N"));
    /// The session file an earlier version leaves, and an older one opens.
    public string File => System.IO.Path.Combine(Path, OlderVersionCopy.FileName);
    public string Library => System.IO.Path.Combine(Path, CrestCore.Application.Library.DirectoryName);
    public string Recovery => System.IO.Path.Combine(Path, LibraryFolder.RecoveryCheckpointName);
    /// The marker that has the cloud transport start over.
    public string CloudRecovery => System.IO.Path.Combine(Library, "cloud-recovery");

    public string InLibrary(LibraryFile file) => System.IO.Path.Combine(Library, file.FileName);

    public StorageDirectory() => Directory.CreateDirectory(Path);

    public void Dispose() => Directory.Delete(Path, recursive: true);
}
