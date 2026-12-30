namespace CrestCore.Application;

/// The files that keep tabs' back and forward histories, one for each tab, in
/// a folder of their own beside the library: `TabHistory/<Space>/<tab>.json`.
/// They stay out of the library so a removed history is gone, with no copy in
/// a recovery checkpoint or in the file older versions open, and a damaged
/// file costs one tab its history.
///
/// Called under the core's lock. Files are written and removed behind the
/// caller by one worker at a time, on a thread of its own so that no other
/// work holds a write up. It writes only the newest contents of each; `Read`
/// sees contents it has not written yet. A device that cannot write a history
/// goes without it.
internal sealed class TabHistoryFolder : IDisposable {
    #region Static Variables

    public const string DirectoryName = "TabHistory";

    /// The most bytes one tab's file may hold.
    public const int MaximumBytes = 4 * 1024 * 1024;

    /// The most tabs of one Space that keep a file; past it, the one written
    /// longest ago goes.
    public const int MaximumTabsPerSpace = 100;

    private const string Extension = ".json";
    private const string PendingExtension = ".pending";

    #endregion

    #region Variables

    private readonly string root;

    /// The Space of each tab that has a file, the one written last at the end.
    private readonly OrderedDictionary<Guid, Guid> spaces = [];

    /// Guards what the worker shares with callers.
    private readonly Lock gate = new();
    /// What each file is to hold, by path, until the worker has written it:
    /// null for a file to remove.
    private readonly Dictionary<string, byte[]?> unwritten = [];
    /// The thread that writes, or wrote last; null before the first write.
    private Thread? worker;
    private bool isWorking;
    private bool isClosed;

    /// The tabs that have a file, with their Spaces.
    public IReadOnlyList<(Guid SpaceId, Guid TabId)> Tabs => [.. spaces.Select(entry => (entry.Value, entry.Key))];

    #endregion

    #region Constructors

    /// The folder in `storageDirectory`, with the histories an earlier launch
    /// left. It is created with the first history.
    public TabHistoryFolder(string storageDirectory) {
        root = Path.Combine(storageDirectory, DirectoryName);
        try {
            foreach (var file in Found().OrderBy(file => file.LastWriteTimeUtc)) {
                if (file.Extension is not (Extension or PendingExtension)) continue;
                if (file.Extension == Extension && Guid.TryParse(file.Directory!.Name, out var space)
                    && Guid.TryParse(Path.GetFileNameWithoutExtension(file.Name), out var tab) && spaces.TryAdd(tab, space)) continue;
                // A write that was cut short, or a second file for one tab.
                Enqueue(file.FullName, contents: null);
            }
        } catch (Exception error) when (IsDeviceFailure(error)) {
            // The histories that could not be listed are replaced as their tabs browse.
        }
    }

    #endregion

    #region Actions - Tabs

    /// Has the file of `tabId`, a tab of `spaceId`, hold `contents`. A file it
    /// had in another Space goes.
    public void Write(Guid spaceId, Guid tabId, byte[] contents) {
        if (spaces.Remove(tabId, out var held) && held != spaceId) Enqueue(PathOf(held, tabId), contents: null);
        spaces[tabId] = spaceId;
        Enqueue(PathOf(spaceId, tabId), contents);
        while (spaces.Count(entry => entry.Value == spaceId) > MaximumTabsPerSpace)
            Remove(spaces.First(entry => entry.Value == spaceId).Key);
    }

    /// What the file of `tabId` holds, or null when the tab has none in
    /// `spaceId` or it cannot be read.
    public byte[]? Read(Guid spaceId, Guid tabId) {
        if (!spaces.TryGetValue(tabId, out var held) || held != spaceId) return null;
        string path = PathOf(spaceId, tabId);
        lock (gate)
            if (unwritten.TryGetValue(path, out var waiting)) return waiting;
        try {
            return new FileInfo(path) is { Exists: true, Length: <= MaximumBytes } ? File.ReadAllBytes(path) : null;
        } catch (Exception error) when (IsDeviceFailure(error)) {
            return null;
        }
    }

    /// Removes the file of `tabId`, if it has one.
    public void Remove(Guid tabId) {
        if (spaces.Remove(tabId, out var spaceId)) Enqueue(PathOf(spaceId, tabId), contents: null);
    }

    #endregion

    #region Actions - Files

    private string PathOf(Guid spaceId, Guid tabId) => Path.Combine(root, spaceId.ToString(), tabId + Extension);

    private FileInfo[] Found() =>
        new DirectoryInfo(root) is { Exists: true } folder ? folder.GetFiles("*", SearchOption.AllDirectories) : [];

    private void Enqueue(string path, byte[]? contents) {
        lock (gate) {
            if (isClosed) return;
            unwritten[path] = contents;
            if (isWorking) return;
            isWorking = true;
            worker = new Thread(WriteAll) { IsBackground = true, Name = "Crest tab histories" };
            worker.Start();
        }
    }

    /// Writes until every file holds what it is to hold.
    private void WriteAll() {
        while (true) {
            KeyValuePair<string, byte[]?> next;
            lock (gate) {
                if (unwritten.Count == 0) {
                    isWorking = false;
                    return;
                }
                next = unwritten.First();
            }
            try {
                Apply(next.Key, next.Value);
            } catch (Exception error) when (IsDeviceFailure(error) || error is OutOfMemoryException) {
                // The tab goes without this history. One that could not be
                // removed is found again at the next launch.
            }
            lock (gate)
                if (ReferenceEquals(unwritten[next.Key], next.Value)) unwritten.Remove(next.Key);
        }
    }

    private static void Apply(string path, byte[]? contents) {
        string folder = Path.GetDirectoryName(path)!;
        if (contents is null) {
            if (!Directory.Exists(folder)) return;
            File.Delete(path);
            if (!Directory.EnumerateFileSystemEntries(folder).Any()) Directory.Delete(folder);
            return;
        }
        Directory.CreateDirectory(folder);
        string pending = path + PendingExtension;
        File.WriteAllBytes(pending, contents);
        File.Move(pending, path, overwrite: true);
    }

    private static bool IsDeviceFailure(Exception error) => error is IOException or UnauthorizedAccessException;

    #endregion

    #region Actions - Lifetime

    /// Finishes every write asked for so far. The folder takes none afterwards.
    public void Dispose() {
        Thread? last;
        lock (gate) {
            isClosed = true;
            last = worker;
        }
        last?.Join();
    }

    #endregion
}
