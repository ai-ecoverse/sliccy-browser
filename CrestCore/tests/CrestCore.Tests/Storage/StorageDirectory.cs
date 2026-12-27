using CrestCore.Application;

namespace CrestCore.Tests;

/// A new directory the test owns, removed with everything in it.
internal sealed class StorageDirectory : IDisposable {
    public string Path { get; } = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "crest-storage-" + Guid.NewGuid().ToString("N"));
    public string File => System.IO.Path.Combine(Path, SessionStorage.FileName);
    public string Recovery => System.IO.Path.Combine(Path, "session.recovery.sqlite");

    public StorageDirectory() => Directory.CreateDirectory(Path);

    public void Dispose() => Directory.Delete(Path, recursive: true);
}
