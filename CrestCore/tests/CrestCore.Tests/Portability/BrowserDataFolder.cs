using System.Text;

namespace CrestCore.Tests;

/// A browser's data folder the test builds, removed with everything in it.
internal sealed class BrowserDataFolder : IDisposable {
    public string Path { get; } = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "crest-import-" + Guid.NewGuid().ToString("N"));

    public BrowserDataFolder() => Directory.CreateDirectory(Path);

    /// Writes `contents` to `name` inside the folder, last changed at
    /// `changed` seconds since 1970, and answers its path.
    public string Write(string name, string contents = "", long changed = 1_000) {
        string file = System.IO.Path.Combine(Path, name);
        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(file)!);
        File.WriteAllBytes(file, Encoding.UTF8.GetBytes(contents));
        File.SetLastWriteTimeUtc(file, DateTime.UnixEpoch.AddSeconds(changed));
        return file;
    }

    /// Copies the file at `source` to `name` inside the folder, last
    /// changed at `changed` seconds since 1970, and answers its path.
    public string Copy(string source, string name, long changed = 1_000) {
        string file = System.IO.Path.Combine(Path, name);
        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(file)!);
        File.Copy(source, file);
        File.SetLastWriteTimeUtc(file, DateTime.UnixEpoch.AddSeconds(changed));
        return file;
    }

    public void Dispose() => Directory.Delete(Path, recursive: true);
}
