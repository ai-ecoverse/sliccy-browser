using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// Journals as the cloud and the native session hand them to the core, and the
/// sessions that sync with them.
internal static class SyncFixtures {
    #region Actions - Journals

    internal static JsonObject SyncTabRecord(Guid id, Guid space, ulong clock, Guid device) => new() {
        ["id"] = new JsonObject { ["kind"] = "tab", ["value"] = id.ToString() },
        ["spaceID"] = SwiftId(space),
        ["version"] = new JsonObject { ["logicalClock"] = clock, ["deviceID"] = device.ToString() },
        ["payload"] = new JsonObject {
            ["type"] = "tab",
            ["value"] = new JsonObject {
                ["id"] = SwiftId(id),
                ["spaceID"] = SwiftId(space),
                ["url"] = "https://example.com/",
                ["title"] = "Example",
                ["placement"] = "saved",
                ["lastActivatedAt"] = 50.0,
                ["orderToken"] = "7fffffffffffffff"
            }
        }
    };

    internal static JsonObject JournalDocument(JsonObject record, ulong? clock = null) => new() {
        ["schemaVersion"] = 1,
        ["deviceID"] = Guid.NewGuid().ToString().ToUpperInvariant(),
        ["logicalClock"] = clock ?? 1UL,
        ["preferences"] = new JsonObject { ["savedStructure"] = true, ["currentTabs"] = true, ["historyAndArchive"] = true, ["extensionSettings"] = false },
        ["records"] = new JsonArray(record.DeepClone()),
        ["pendingRecordIDs"] = new JsonArray(record["id"]!.DeepClone())
    };

    internal static JsonObject SyncProjectionPreferences(bool saved = true, bool current = true, bool history = true)
        => new() { ["savedStructure"] = saved, ["currentTabs"] = current, ["historyAndArchive"] = history };

    /// The journal and session merging `records`, records in the journal's
    /// form, into `session`, or replacing it with them, make at `now`.
    internal static NativeSyncSessionTransition Transition(NativeSyncJournal journal, JsonNode session, JsonNode records, bool replacing,
        double now) => NativeSyncSessionTransition.Prepare(journal, StoredSessionCodec.DecodeSession(session.AsObject()), records.AsArray(), replacing,
        StoredSessionCodec.Date(now), emptySpace: null, access: null, new SystemIdSource());

    /// The record of the `kind` named `id` in the journal `sync` holds.
    internal static JsonNode Journaled(NativeSyncAuthority sync, string kind, Guid id) =>
        JsonNode.Parse(sync.Snapshot.Read())!["records"]!.AsArray().Single(record => record!["id"]!["kind"]!.GetValue<string>() == kind
            && Guid.Parse(record["id"]!["value"]!.GetValue<string>()) == id)!;

    #endregion

    #region Actions - Syncing

    /// A persistent session that syncs, after its launch stage.
    internal static (NativeSessionAuthority Session, NativeSyncAuthority Sync) Syncing(JsonNode session) {
        var owner = TestWorkspaces.Session(session);
        return (owner, Syncing(owner));
    }

    /// A sync component `owner` stages into, with the launch stage run.
    internal static NativeSyncAuthority Syncing(NativeSessionAuthority owner) {
        var sync = new NativeSyncAuthority(NativeSyncJournal.Fresh(Guid.NewGuid()));
        owner.AttachSync(sync);
        sync.Flush();
        return sync;
    }

    /// A core keeping `document` in its file, with `journal` when there is one
    /// and without its seed marker unless it `keepsSeed`, opened as a launch
    /// opens it once its launch stage settled.
    internal static StoredSync StoredSyncing(StorageDirectory directory, JsonObject document, bool keepsSeed = false,
        JsonObject? journal = null, IClock? clock = null, IIdSource? ids = null) {
        var session = document["session"]!.AsObject();
        if (!keepsSeed) session.Remove("disposableSeedMarker");
        var configuration = new AppConfiguration(directory.Path, DevicePlatform.Desktop);
        var app = clock is null && ids is null ? new CrestApp(configuration)
            : new CrestApp(configuration, clock ?? new SystemClock(), ids ?? new TestIds());
        var answered = app.Send(Adoption(session, journal));
        var (workspace, opened) = TestWorkspaces.OpenStored(app);
        var sync = app.StoredSync!;
        sync.Flush();
        _ = DrainUntil(app, changes => changes.OfType<Saved>().Any(), [.. answered, .. opened]);
        return new(app, workspace, app.Workspace(workspace), sync);
    }

    /// The version of the record format the cloud's transport carries.
    internal const int TransportSchema = 3;

    #endregion
}
