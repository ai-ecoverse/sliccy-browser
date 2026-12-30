using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

public sealed class SyncJournalTests {
    /// `journal` after staging `payloads`, everything a session holds that
    /// syncs, with no tab archived and no Space being deleted.
    private static NativeSyncJournal Staging(NativeSyncJournal journal, SyncDeletionReason reason, double now, params JsonNode[] payloads) =>
        journal.Stage(new JsonArray([.. payloads.Select(payload => (JsonNode?)payload.DeepClone())]), new Dictionary<Guid, ArchiveReason>(),
            new HashSet<Guid>(), reason, now, removals: null, emptied: null, preservedHistory: null, out _);

    [Fact]
    public void UUIDLetterCaseDoesNotCreateEditsButCaseChangesInTitlesStillDo() {
        var record = SyncTabRecord(Guid.NewGuid(), Guid.NewGuid(), 1, Guid.NewGuid());
        var payload = record["payload"]!["value"]!;
        payload["title"] = "ABCDEFAB-1234-1234-1234-ABCDEFABCDEF";
        var document = JournalDocument(record);
        var journal = new NativeSyncJournal(Bytes(document));
        var desired = record["payload"]!.DeepClone();
        desired["value"]!["id"]!["rawValue"] = IdForTest(payload["id"]!).ToLowerInvariant();
        desired["value"]!["spaceID"]!["rawValue"] = IdForTest(payload["spaceID"]!).ToLowerInvariant();
        var unchanged = Staging(journal, SyncDeletionReason.Superseded, 100, desired);
        Assert.Equal(1UL, JsonNode.Parse(unchanged.Read())!["logicalClock"]!.GetValue<ulong>());
        desired["value"]!["title"] = payload["title"]!.GetValue<string>().ToLowerInvariant();
        Assert.Equal(2UL, JsonNode.Parse(Staging(unchanged, SyncDeletionReason.Superseded, 100, desired).Read())!["logicalClock"]!.GetValue<ulong>());
        static string IdForTest(JsonNode value) => value["rawValue"]!.GetValue<string>();
    }

    [Fact]
    public void TimestampEncodingDoesNotCreateEditsButDifferentDateValuesStillDo() {
        var record = SyncTabRecord(Guid.NewGuid(), Guid.NewGuid(), 1, Guid.NewGuid());
        record["payload"]!["value"]!["positionModifiedAt"] = JsonNode.Parse("811615335.98");
        var document = JournalDocument(record);
        var journal = new NativeSyncJournal(Bytes(document));
        var desired = record["payload"]!.DeepClone();
        desired["value"]!["positionModifiedAt"] = JsonNode.Parse("811615335.98000002");
        var unchanged = Staging(journal, SyncDeletionReason.Superseded, 100, desired);
        Assert.Equal(1UL, JsonNode.Parse(unchanged.Read())!["logicalClock"]!.GetValue<ulong>());
        desired["value"]!["positionModifiedAt"] = Math.BitIncrement(811615335.98);
        Assert.Equal(2UL, JsonNode.Parse(Staging(unchanged, SyncDeletionReason.Superseded, 100, desired).Read())!["logicalClock"]!.GetValue<ulong>());
    }

    [Fact]
    public void RestagingRetainsAdditiveFieldsWithoutRevivingClearedFieldsOrRemovedMembers() {
        var session = SavedSession().Document["session"]!.AsObject();
        var payload = NativeSyncProjection.Project(session, SyncProjectionPreferences(), [])[0]!.AsObject();
        var groupA = new JsonObject { ["id"] = SwiftId(Guid.NewGuid()), ["customTitle"] = "Clear me", ["futureGroup"] = "a" };
        var groupB = new JsonObject { ["id"] = SwiftId(Guid.NewGuid()), ["futureGroup"] = "b" };
        var removed = new JsonObject { ["id"] = SwiftId(Guid.NewGuid()), ["futureGroup"] = "removed" };
        payload["futureEnvelope"] = new JsonArray(true, "opaque", null);
        payload["value"]!["futureSpace"] = ulong.MaxValue;
        payload["value"]!["branding"] = new JsonObject {
            ["futureBranding"] = "kept",
            ["symbolColor"] = new JsonObject { ["red"] = 1.0 },
            ["crest"] = new JsonObject { ["symbol"] = "lion", ["charge"] = new JsonObject { ["kind"] = "system", ["value"] = "star" }, ["futureCrest"] = 4 }
        };
        payload["value"]!["splitGroups"] = new JsonArray(groupA, groupB, removed);
        var record = new JsonObject {
            ["id"] = new JsonObject { ["kind"] = "space", ["value"] = IdForTest(payload["value"]!["id"]!) },
            ["spaceID"] = payload["value"]!["id"]!.DeepClone(),
            ["payload"] = payload.DeepClone(),
            ["version"] = new JsonObject { ["logicalClock"] = 1UL, ["deviceID"] = Guid.NewGuid().ToString() },
            ["futureRecord"] = "kept"
        };
        var document = JournalDocument(record);
        var journal = new NativeSyncJournal(Bytes(document));
        var desired = payload.DeepClone().AsObject(); desired.Remove("futureEnvelope");
        var value = desired["value"]!.AsObject(); value.Remove("futureSpace"); value["name"] = "Renamed";
        value["branding"] = new JsonObject { ["crest"] = new JsonObject { ["symbol"] = "oak" } };
        value["splitGroups"] = new JsonArray(new JsonObject { ["id"] = groupB["id"]!.DeepClone() }, new JsonObject { ["id"] = groupA["id"]!.DeepClone() });
        var updated = new NativeSyncJournal(Staging(journal, SyncDeletionReason.ExplicitDelete, 100, desired).Read());
        var result = JsonNode.Parse(updated.Read())!["records"]![0]!;
        Assert.Equal("kept", result["futureRecord"]!.GetValue<string>());
        Assert.True(JsonNode.DeepEquals(payload["futureEnvelope"], result["payload"]!["futureEnvelope"]));
        var body = result["payload"]!["value"]!;
        Assert.Equal(ulong.MaxValue, body["futureSpace"]!.GetValue<ulong>());
        Assert.Equal("Renamed", body["name"]!.GetValue<string>());
        Assert.Equal("kept", body["branding"]!["futureBranding"]!.GetValue<string>());
        Assert.Equal(4, body["branding"]!["crest"]!["futureCrest"]!.GetValue<int>());
        Assert.Null(body["branding"]!["symbolColor"]); Assert.Null(body["branding"]!["crest"]!["charge"]);
        Assert.Equal(new[] { "b", "a" }, body["splitGroups"]!.AsArray().Select(g => g!["futureGroup"]!.GetValue<string>()));
        Assert.Null(body["splitGroups"]![1]!["customTitle"]);
        Assert.Equal(2UL, JsonNode.Parse(Staging(updated, SyncDeletionReason.ExplicitDelete, 100, desired).Read())!["logicalClock"]!.GetValue<ulong>());
        var deleted = Staging(updated, SyncDeletionReason.ExplicitDelete, 101);
        Assert.Null(JsonNode.Parse(deleted.Read())!["records"]![0]!["payload"]);
        Assert.Equal("explicitDelete", JsonNode.Parse(deleted.Read())!["records"]![0]!["tombstone"]!["reason"]!.GetValue<string>());
        static string IdForTest(JsonNode value) => value["rawValue"]!.GetValue<string>();
    }

    [Fact]
    public void ReusingStagedHistoryMatchesStagingItAllAcrossHistoryAndTabChanges() {
        // The same session decoded again shares no history list, so nothing staged for it is reused.
        static SessionState Fresh(SessionState session) => StoredSessionCodec.DecodeSession(StoredSessionCodec.Encode(session));
        var f = new OrderSpace();
        var first = StoredSessionCodec.DecodeSession(f.Session);
        var visit1 = new HistoryEntryState(Guid.NewGuid(), "https://order.example/one", "One",
            DateTimeOffset.FromUnixTimeSeconds(1_700_000_000), DateTimeOffset.FromUnixTimeSeconds(1_700_000_100), 1);
        var visit2 = new HistoryEntryState(Guid.NewGuid(), "https://order.example/two", "Two",
            DateTimeOffset.FromUnixTimeSeconds(1_700_000_200), DateTimeOffset.FromUnixTimeSeconds(1_700_000_300), 2);
        var s0 = first with {
            Spaces = [
                first.Spaces[0] with { History = [visit1] },
                first.Spaces[1] with { History = [visit2] },
                .. first.Spaces.Skip(2)
            ]
        };
        var deviceId = Guid.NewGuid();
        var reused = NativeSyncJournal.Fresh(deviceId).Stage(s0, SyncDeletionReason.Retention, 100);
        var full = NativeSyncJournal.Fresh(deviceId).Stage(Fresh(s0), SyncDeletionReason.Retention, 100);
        Assert.Equal(full.Read(), reused.Read());

        // Tab edit with unchanged per-Space history lists reuses cached history records identically.
        var renamedTab = s0.Spaces[0].Tabs[0] with { Title = "Moved" };
        var s1 = s0 with {
            Spaces = [
                s0.Spaces[0] with { Tabs = [renamedTab, .. s0.Spaces[0].Tabs.Skip(1)] },
                .. s0.Spaces.Skip(1)
            ]
        };
        reused = reused.Stage(s1, SyncDeletionReason.Superseded, 200);
        full = full.Stage(Fresh(s1), SyncDeletionReason.Superseded, 200);
        Assert.Equal(full.Read(), reused.Read());

        // History edit in Space 0 while Space 1's history list stays shared.
        var visit3 = new HistoryEntryState(Guid.NewGuid(), "https://order.example/three", "Three",
            DateTimeOffset.FromUnixTimeSeconds(1_700_000_400), DateTimeOffset.FromUnixTimeSeconds(1_700_000_500), 1);
        var s2 = s1 with {
            Spaces = [
                s1.Spaces[0] with { History = [visit1, visit3] },
                .. s1.Spaces.Skip(1)
            ]
        };
        reused = reused.Stage(s2, SyncDeletionReason.Superseded, 300);
        full = full.Stage(Fresh(s2), SyncDeletionReason.Superseded, 300);
        Assert.Equal(full.Read(), reused.Read());

        // Clearing Space 1's history tombstones its history record identically.
        var s3 = s2 with {
            Spaces = [
                s2.Spaces[0],
                s2.Spaces[1] with { History = [] },
                .. s2.Spaces.Skip(2)
            ]
        };
        reused = reused.Stage(s3, SyncDeletionReason.ExplicitDelete, 400);
        full = full.Stage(Fresh(s3), SyncDeletionReason.ExplicitDelete, 400);
        Assert.Equal(full.Read(), reused.Read());
    }

}
