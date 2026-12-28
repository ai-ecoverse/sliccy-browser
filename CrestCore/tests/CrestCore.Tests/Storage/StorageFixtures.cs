using System.Runtime.CompilerServices;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// The session file as a test writes it, reads it and makes it fail, and the
/// apps that keep one.
internal static class StorageFixtures {
    #region Actions - The file

    /// Writes a session file the way an earlier release did: one table, one
    /// row per part, storage version 1.
    internal static void WriteStoredFile(string file, JsonObject session, JsonObject? journal, int version = 1) {
        using var connection = SqliteConnection.Open(file, Sqlite.OpenReadWrite | Sqlite.OpenCreate);
        connection.Execute("CREATE TABLE checkpoint (part TEXT PRIMARY KEY, data BLOB NOT NULL)");
        connection.Execute($"PRAGMA user_version={version}");
        var core = session.DeepClone().AsObject();
        foreach (var space in core["spaces"]!.AsArray()) {
            var id = Guid.Parse(space!["id"]!["rawValue"]!.GetValue<string>());
            connection.Write("history." + id.ToString("D").ToUpperInvariant(), Bytes(space["history"]!));
            space["history"] = new JsonArray();
        }
        connection.Write("core", Bytes(core));
        if (journal is not null) connection.Write("journal", Bytes(journal));
    }

    internal static Dictionary<string, byte[]> StoredParts(string file) {
        using var connection = SqliteConnection.Open(file, Sqlite.OpenReadOnly);
        return connection.Parts().ToDictionary(part => part, part => connection.Read(part)!, StringComparer.Ordinal);
    }

    internal static JsonObject StoredCore(Dictionary<string, byte[]> parts) => JsonNode.Parse(parts["core"])!.AsObject();

    internal static void AssertSameParts(Dictionary<string, byte[]> expected, Dictionary<string, byte[]> actual) {
        Assert.Equal(expected.Keys.Order(StringComparer.Ordinal), actual.Keys.Order(StringComparer.Ordinal));
        foreach (var (part, bytes) in expected) Assert.True(bytes.AsSpan().SequenceEqual(actual[part]), $"{part} changed");
    }

    /// Makes the file refuse every write to `part`, as a full disk or a
    /// failing device refuses one mid-transaction.
    internal static void RefuseWrites(string file, string part) {
        using var connection = SqliteConnection.Open(file, Sqlite.OpenReadWrite);
        RefuseWrites(connection, part);
    }

    /// Has the file `connection` opened refuse every write of `part`, within
    /// the transaction it may hold.
    internal static void RefuseWrites(SqliteConnection connection, string part) {
        foreach (var operation in new[] { "INSERT", "UPDATE" })
            connection.Execute($"CREATE TRIGGER refuse_{operation} BEFORE {operation} ON checkpoint WHEN NEW.part = '{part}' "
                + "BEGIN SELECT RAISE(ABORT, 'refused'); END");
    }

    internal static void AcceptWrites(string file) {
        using var connection = SqliteConnection.Open(file, Sqlite.OpenReadWrite);
        connection.Execute("DROP TRIGGER refuse_INSERT");
        connection.Execute("DROP TRIGGER refuse_UPDATE");
    }

    #endregion

    #region Actions - Launching

    /// Gives an empty file `document` as its first session, as a launch does
    /// when the installed release kept that session whole, with `journal`.
    internal static AdoptLegacySession Adoption(JsonObject document, JsonObject? journal = null) =>
        new(new LegacySession(Core: null, WholeGraph: Bytes(document), History: [], journal is null ? null : Bytes(journal)),
            Seed: null);

    /// The values an installed release left in its defaults: its session core
    /// with the selection it stored, each Space's history and its journal, from
    /// a session the installed app wrote.
    internal static (JsonObject Core, LegacySession Values, JsonObject Journal) InstalledDefaults() {
        var parts = StoredParts(Path.Combine(AppContext.BaseDirectory, "Storage", "Fixtures", "installed-session.sqlite"));
        var core = StoredCore(parts);
        var spaces = core["spaces"]!.AsArray();
        core["selectedSpaceID"] = spaces[1]!["id"]!.DeepClone();
        spaces[1]!["selectedTabID"] = spaces[1]!["tabs"]![2]!["id"]!.DeepClone();
        var history = spaces.Select(space => new LegacyHistory(SpaceId(space!), parts[$"history.{SpaceId(space!).ToString().ToUpperInvariant()}"]))
            .ToArray();
        var journal = JsonNode.Parse(parts["journal"])!.AsObject();
        return (core, new LegacySession(Bytes(core), WholeGraph: null, history, parts["journal"]), journal);
    }

    /// The seed a platform hands an adoption, as it builds one.
    internal static SessionState SeedSession() => StoredSessionCodec.DecodeInstalledSession(SavedSession().Document["session"]!.AsObject());

    /// An app over a new file holding the installed session, with its
    /// persistent workspace and the session's Spaces.
    internal static (CrestApp App, Guid Workspace, JsonArray Spaces) DeviceApp(StorageDirectory directory, JsonObject? core = null,
        DevicePlatform? platform = null) {
        var app = new CrestApp(new AppConfiguration(directory.Path, platform ?? DevicePlatform.Desktop));
        var (installedCore, installed, _) = InstalledDefaults();
        var session = core ?? installedCore;
        if (app.StoredSync is null) app.Send(new AdoptLegacySession(installed with { Core = Bytes(session) }, SeedSession()));
        // The file's session joins the device when a launch opens it.
        var (workspace, _) = TestWorkspaces.OpenStored(app);
        var opened = app.Workspace(workspace).Current;
        var spaces = StoredSessionCodec.Encode(opened)["spaces"]!.AsArray();
        TestGrants.UnlockGuarded(app.Send, workspace, opened);
        app.Drain();
        return (app, workspace, spaces);
    }

    /// The session `app` keeps in its file, opened as a launch opens it, in
    /// the stored format with each Space's history inside it.
    internal static JsonObject StoredDocument(CrestApp app) =>
        StoredSessionCodec.Encode(app.Workspace(TestWorkspaces.OpenStored(app).Workspace).Current);

    #endregion

    #region Actions - Waiting

    /// Drains `app` until `done` holds for what arrived, starting from the
    /// changes an intent already `answered`: a change the core started
    /// before that intent returned travels in its answer instead. The test
    /// fails, naming what it waited for, when that never arrives.
    internal static IReadOnlyList<Change> DrainUntil(CrestApp app, Func<IReadOnlyList<Change>, bool> done,
        IReadOnlyList<Change>? answered = null, [CallerArgumentExpression(nameof(done))] string? awaited = null) {
        var drained = new List<Change>(answered ?? []);
        var deadline = DateTime.UtcNow.AddSeconds(10);
        while (!done(drained)) {
            Assert.True(DateTime.UtcNow < deadline, $"Nothing the core announced in 10 seconds met: {awaited}");
            drained.AddRange(app.Drain());
            Thread.Sleep(5);
        }
        return drained;
    }

    /// Stages what `app` holds, then drains it until a launch over an adopted
    /// session has saved it and staged it. Attaching sync first announces the
    /// journal it found, which holds nothing to upload, and the launch stage
    /// announces what it staged after it, a drain later when the save already
    /// travelled in the answer.
    internal static IReadOnlyList<Change> DrainLaunch(CrestApp app, IReadOnlyList<Change> answered) {
        app.StoredSync!.Flush();
        return DrainUntil(app, changes => changes.OfType<Saved>().Any()
            && changes.Any(change => change is SyncJournalChanged { PendingRecords: > 0 }), answered);
    }

    #endregion
}
