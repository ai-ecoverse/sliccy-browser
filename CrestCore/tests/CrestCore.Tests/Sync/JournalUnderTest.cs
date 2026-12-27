using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Tests.Session;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// One device's sync journal, driven as the stager and the transport drive
/// it: staged from a whole session in the stored format, merged with
/// records in the journal's form, and acknowledged at the versions it holds.
internal sealed class JournalUnderTest {
    #region Variables

    /// The journal the last transition answered.
    public NativeSyncJournal Journal { get; private set; }

    /// The journal as it is stored.
    public JsonObject Document => JsonNode.Parse(Journal.Read())!.AsObject();

    /// Every record the journal holds, in the order of their names.
    public IReadOnlyList<JsonObject> Records => [.. Document["records"]!.AsArray().Select(record => record!.AsObject())];

    /// The names of the records that wait to upload.
    public IReadOnlySet<string> Pending =>
        Document["pendingRecordIDs"]!.AsArray().Select(id => RecordName(id!)).ToHashSet(StringComparer.Ordinal);

    public ulong Clock => Document["logicalClock"]!.GetValue<ulong>();

    #endregion

    #region Constructors

    /// A journal of `device` that has staged nothing, syncing the categories
    /// named.
    public JournalUnderTest(Guid device, bool savedStructure = true, bool currentTabs = true, bool historyAndArchive = true) =>
        Journal = new(Bytes(new JsonObject {
            ["schemaVersion"] = 1,
            ["deviceID"] = device.ToString("D").ToUpperInvariant(),
            ["logicalClock"] = 0,
            ["preferences"] = new JsonObject {
                ["savedStructure"] = savedStructure,
                ["currentTabs"] = currentTabs,
                ["historyAndArchive"] = historyAndArchive,
                ["extensionSettings"] = true
            },
            ["records"] = new JsonArray(),
            ["pendingRecordIDs"] = new JsonArray()
        }));

    public JournalUnderTest(NativeSyncJournal journal) => Journal = journal;

    #endregion

    #region Actions - Transitions

    /// Stages `session` as the core writes it, `at` seconds after 1970,
    /// deleting what it no longer holds, where that authorizes a deletion,
    /// for `reason`, an explicit deletion unless named, and marking the
    /// folders `emptied` names emptied instead.
    public void Stage(JsonObject session, SyncDeletionReason? reason = null, double at = 100, params Guid[] emptied) =>
        Journal = Journal.Stage(StoredSessionCodec.DecodeSession(session), reason ?? SyncDeletionReason.ExplicitDelete, At(at),
            emptied: emptied.Select(SyncRecordKind.Folder.RecordName).ToHashSet(StringComparer.Ordinal));

    /// Merges `records`, in the journal's form, as they arrived from the
    /// cloud `at` seconds after 1970.
    public void Merge(IEnumerable<JsonObject> records, double at = 100) =>
        Journal = Journal.Merge(new JsonArray([.. records.Select(record => (JsonNode?)record.DeepClone())]), At(at));

    public void Merge(params JsonObject[] records) => Merge(records.AsEnumerable());

    /// Rebases above the cloud's `records` from `session`, `at` seconds after
    /// 1970, as the person's choice of this device's copy does.
    public void Overwrite(JsonObject session, IEnumerable<JsonObject> records, double at) =>
        Journal = Journal.Overwrite(StoredSessionCodec.DecodeSession(session),
            new JsonArray([.. records.Select(record => (JsonNode?)record.DeepClone())]), At(at));

    /// The cloud saved every record that waits to upload, at the version the
    /// journal holds it at.
    public void MarkUploaded() => Acknowledge([.. Pending.Select(name => (name, Version(name)))]);

    /// The cloud saved the record `name` names at `version`.
    public void MarkUploaded(string name, JsonNode version) => Acknowledge([(name, version)]);

    private void Acknowledge(IReadOnlyList<(string Name, JsonNode Version)> uploads) =>
        Journal = Journal.Acknowledge([.. uploads.Select(upload => new UploadedRecord(Reference(upload.Name), SyncVersionOf(upload.Version)))]);

    #endregion

    #region Actions - Reading

    /// The session this journal's records make of `local`, a session in the
    /// stored format, repaired, as the device that holds `local` shows it.
    public JsonObject Materialize(JsonObject local) {
        var now = At(1_000_000);
        var records = NativeSyncEvaluator.Reconcile(Journal.Records);
        var session = StoredSessionMaintenance.Materialize(Canonical(local), Journal.Preferences, records, now);
        return StoredSessionMaintenance.Repair(session, now, ids: new TestIds());
    }

    /// The record of `kind` with identity `id`, or null when the journal
    /// holds none.
    public JsonObject? Record(SyncRecordKind kind, Guid id) => Records.SingleOrDefault(record => RecordName(record["id"]!) == Name(kind, id));

    /// The payload value of the record of `kind` with identity `id`, or null
    /// when it is a tombstone or absent.
    public JsonObject? Value(SyncRecordKind kind, Guid id) => Record(kind, id)?["payload"]?["value"]?.AsObject();

    /// Every payload value of `kind`.
    public IReadOnlyList<JsonObject> Values(SyncRecordKind kind) => [.. Records
        .Where(record => record["id"]!["kind"]!.GetValue<string>() == kind.Name && record["payload"] is not null)
        .Select(record => record["payload"]!["value"]!.AsObject())];

    /// The version the journal holds the record `name` names at.
    public JsonNode Version(string name) => Records.Single(record => RecordName(record["id"]!) == name)["version"]!.DeepClone();

    #endregion
}
