using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace CrestCore.Application;

/// Where ad blocking keeps what it downloads and compiles: the text of each
/// list, the content rules and engine filters made from them, and the state of
/// each copy, as files in a `ContentFilter` folder beside the session file. A
/// core without a storage directory holds the texts and the rules in memory
/// instead, and nothing it could restore. Its owner closes it once no worker
/// runs, after which a report or a change writes nothing.
internal sealed class FilterFolder(string? storageDirectory) {
    #region Static Variables

    private const string EngineExtension = ".dat";
    /// What the names of the filters for protected pages start with, beside
    /// the engine's own in the same folder.
    private const string ProtectedPrefix = "protected-";
    /// How the state file names what it holds.
    private const string ListsMember = "lists";

    #endregion

    #region Variables

    private readonly string? root = storageDirectory is null ? null : Path.Combine(storageDirectory, "ContentFilter");
    private string Rules => Path.Combine(root ?? "", "rules");
    private string Engines => Path.Combine(root ?? "", "engine");
    private string State => Path.Combine(root ?? "", "state.json");
    private bool closed;

    /// Without a folder: what each path would hold.
    private readonly Dictionary<string, string> held = [];
    private readonly Lock gate = new();

    #endregion

    #region Actions - Lists

    internal string? Text(string name) => Read(ListPath(name));

    /// The text of the list `name` as it was downloaded, with a UTF-8 byte
    /// order mark if it has one, which `Text` removes.
    internal string? ExactText(string name) =>
        root is null ? Text(name) : Encoding.UTF8.GetString(File.ReadAllBytes(ListPath(name)));

    internal bool HoldsText(string name) => File.Exists(ListPath(name));

    /// Keeps a download's text, unless the folder closed.
    internal void KeepText(string name, byte[] bytes, string text) {
        if (!closed) Write(ListPath(name), bytes, text);
    }

    internal void RemoveText(string name) {
        if (root is null) {
            lock (gate) held.Remove(ListPath(name));
        } else if (!closed) {
            Remove(ListPath(name));
        }
    }

    private string ListPath(string name) => Path.Combine(root ?? "", "lists", name + ".txt");

    #endregion

    #region Actions - Content rules

    /// The source of the compiled list `identifier`, or null when the folder
    /// holds none, or the device cannot read it or make room for it now.
    internal string? RuleList(string identifier) {
        try {
            return Read(RuleListPath(identifier));
        } catch (OutOfMemoryException) {
            return null;
        }
    }

    /// Keeps the source `write` writes, in UTF-8, as the compiled list
    /// `identifier`.
    internal void KeepRuleList(string identifier, Action<Stream> write) {
        string path = RuleListPath(identifier);
        if (root is not null) {
            WriteAtomically(path, write);
            return;
        }
        using var source = new MemoryStream();
        write(source);
        lock (gate) held[path] = Encoding.UTF8.GetString(source.GetBuffer(), 0, (int)source.Length);
    }

    /// The compiled lists an earlier launch stored for `key`, each named by
    /// `identifier`, or null unless every one is still there.
    internal IReadOnlyList<string>? StoredRuleLists(string key, Func<string, int, string> identifier) {
        if (root is null || !int.TryParse(Read(CountPath(key)), out int count)) return null;
        var identifiers = Enumerable.Range(0, count).Select(index => identifier(key, index)).ToList();
        return identifiers.All(name => File.Exists(RuleListPath(name))) ? identifiers : null;
    }

    /// Notes how many compiled lists `key` takes, so a later launch restores them.
    internal void KeepRuleListCount(string key, int count) {
        if (root is null) return;
        try {
            WriteAtomically(CountPath(key), Encoding.UTF8.GetBytes(count.ToString(CultureInfo.InvariantCulture)));
        } catch (Exception error) when (IsDeviceFailure(error)) {
            // The rules stay in force; the next launch converts them again.
        }
    }

    /// Removes what is stored under none of the names in force, `current`, and
    /// those before them, `recent`. In memory only `current` stays, since
    /// nothing there is restored.
    internal void KeepOnlyRules(IReadOnlySet<string> current, IReadOnlySet<string> recent) {
        if (root is null) {
            lock (gate) {
                foreach (var path in held.Keys.Where(path => Path.GetDirectoryName(path) == Rules && !current.Contains(NameAt(path))).ToList())
                    held.Remove(path);
            }
            return;
        }
        try {
            foreach (var path in Directory.EnumerateFiles(Rules))
                if (!current.Contains(NameAt(path)) && !recent.Contains(NameAt(path))) File.Delete(path);
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
            // Stale files are left for the next set to remove.
        }
    }

    private string RuleListPath(string identifier) => Path.Combine(Rules, identifier + ".json");

    private string CountPath(string key) => Path.Combine(Rules, key + ".count");

    #endregion

    #region Actions - Engine filters

    /// The filter an earlier compile saved for `key`, with `resources`, or
    /// null. A filter this library cannot read, such as one a previous version
    /// saved, is compiled again.
    internal ContentFilter? Engine(string key, string? resources, bool isProtected) {
        string path = EnginePath(key, isProtected);
        return root is not null && File.Exists(path) ? ContentFilter.Load(File.ReadAllBytes(path), resources) : null;
    }

    /// Saves the filter compiled for `key` in place of the last of its kind.
    internal void KeepEngine(string key, ContentFilter filter, bool isProtected) {
        if (root is null) return;
        string path = EnginePath(key, isProtected);
        WriteAtomically(path, filter.Save());
        foreach (var stale in Directory.EnumerateFiles(Engines, "*" + EngineExtension)) {
            string name = NameAt(stale);
            if (name != NameAt(path) && name.StartsWith(ProtectedPrefix, StringComparison.Ordinal) == isProtected) File.Delete(stale);
        }
    }

    private string EnginePath(string key, bool isProtected) =>
        Path.Combine(Engines, (isProtected ? ProtectedPrefix : "") + key[..16] + EngineExtension);

    #endregion

    #region Actions - State

    /// The state of each copy a previous launch kept, or null when none reads.
    internal JsonObject? CopyStates() {
        try {
            return Read(State) is { } text ? JsonNode.Parse(text)?[ListsMember] as JsonObject : null;
        } catch (JsonException) {
            return null;
        }
    }

    /// Keeps the state of each copy, unless the folder closed.
    internal void KeepCopyStates(JsonObject copies) {
        if (root is null || closed) return;
        try {
            WriteAtomically(State, Encoding.UTF8.GetBytes(new JsonObject { [ListsMember] = copies }.ToJsonString()));
        } catch (Exception error) when (IsDeviceFailure(error)) {
            // The copies stay in memory; the next save writes them.
        }
    }

    internal void Close() => closed = true;

    #endregion

    #region Actions - Files

    /// Whether `error` is the device failing content blocking rather than a
    /// fault in it: storage that refuses a read or write, or no room for a
    /// list's megabytes of text. Content blocking then keeps what it has and
    /// tries again later; the app never stops for it.
    internal static bool IsDeviceFailure(Exception error) =>
        error is IOException or UnauthorizedAccessException or OutOfMemoryException;

    private static string NameAt(string path) => Path.GetFileNameWithoutExtension(path);

    private string? Read(string path) {
        if (root is null) {
            lock (gate) return held.GetValueOrDefault(path);
        }
        try {
            return File.ReadAllText(path);
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
            return null;
        }
    }

    private void Write(string path, byte[] bytes, string text) {
        if (root is not null) {
            WriteAtomically(path, bytes);
            return;
        }
        lock (gate) held[path] = text;
    }

    private static void WriteAtomically(string path, byte[] bytes) => WriteAtomically(path, file => file.Write(bytes));

    private static void WriteAtomically(string path, Action<Stream> write) {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        string pending = path + ".pending";
        try {
            using (var file = File.Create(pending)) write(file);
            File.Move(pending, path, overwrite: true);
        } catch (Exception error) when (IsDeviceFailure(error)) {
            // A part-written file would only take room the device may lack.
            Remove(pending);
            throw;
        }
    }

    /// Deletes `path` if the device lets it. A file left behind takes room
    /// but is never read, since nothing names it any more.
    private static void Remove(string path) {
        try {
            File.Delete(path);
        } catch (Exception error) when (IsDeviceFailure(error)) {
            // The next write of the same name replaces it.
        }
    }

    #endregion
}
