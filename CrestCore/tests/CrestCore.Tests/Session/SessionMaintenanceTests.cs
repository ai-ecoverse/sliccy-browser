using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using CrestCore.Tests.Session;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

public sealed class SessionMaintenanceTests {
    [Fact]
    public void SessionRepairIsAtomicAndReidentifiesRuntimeCollisions() {
        var source = SavedSession().Document["session"]!.AsObject();
        source["spaces"]!.AsArray().Add(source["spaces"]![0]!.DeepClone());
        var before = Bytes(source);
        var result = StoredSessionMaintenance.Repair(source, 800000000, new SystemIdSource(), out var origins);
        Assert.Equal(before, Bytes(source));
        Assert.NotEqual(result["spaces"]![0]!["id"]!.ToJsonString(), result["spaces"]![1]!["id"]!.ToJsonString());
        Assert.NotEqual(result["spaces"]![0]!["profile"]!["id"]!.ToJsonString(), result["spaces"]![1]!["profile"]!["id"]!.ToJsonString());
        Assert.NotEqual(result["spaces"]![0]!["tabs"]![0]!["id"]!.ToJsonString(), result["spaces"]![1]!["tabs"]![0]!["id"]!.ToJsonString());
        Assert.Equal(1, origins[^1].SpaceIndex);
        Assert.True(JsonNode.DeepEquals(result, StoredSessionMaintenance.Repair(result, 800000001)));
    }

    [Fact]
    public void PreparedSyncFailureCannotAdvanceTheJournalAfterLocalStaging() {
        var fixture = SavedSession(); var session = fixture.Document["session"]!.AsObject();
        var initial = JournalDocument(SyncTabRecord(fixture.Tab, fixture.Space, 1, Guid.NewGuid()));
        var journal = new NativeSyncJournal(Bytes(initial)); var before = journal.Read().ToArray();
        var space = NativeSyncProjection.Project(session, SyncProjectionPreferences(), [])
            .Single(n => n!["type"]!.GetValue<string>() == "space")!;
        space["value"]!["profileID"] = Guid.NewGuid().ToString("D");
        var incoming = new JsonObject {
            ["id"] = new JsonObject { ["kind"] = "space", ["value"] = fixture.Space.ToString("D") },
            ["spaceID"] = SwiftId(fixture.Space),
            ["payload"] = space.DeepClone(),
            ["version"] = new JsonObject { ["logicalClock"] = 900UL, ["deviceID"] = Guid.NewGuid().ToString("D") }
        };
        var error = Assert.Throws<SyncRecordsFlawedException>(() =>
            Transition(journal, session.DeepClone(), new JsonArray(incoming), replacing: false, now: 800000000.0));
        Assert.Equal(SyncRecordFlaw.ProfileChanged, error.Flaw);
        Assert.Equal(before, journal.Read());
    }

    [Fact]
    public void CloudReplacementCannotDiscardLocallyAuthorizedCleanup() {
        var fixture = SavedSession(); var session = Canonical(fixture.Document["session"]!.AsObject());
        session["spaceDeletions"] = new JsonArray(new JsonObject {
            ["spaceID"] = session["spaces"]![0]!["id"]!.DeepClone(),
            ["profileID"] = session["spaces"]![0]!["profile"]!["id"]!.DeepClone(),
            ["operationID"] = Guid.NewGuid().ToString("D").ToUpperInvariant()
        });
        var initial = JournalDocument(SyncTabRecord(fixture.Tab, fixture.Space, 1, Guid.NewGuid()));
        var journal = new NativeSyncJournal(Bytes(initial));
        var transition = Transition(journal, session.DeepClone(), new JsonArray(), replacing: true, now: 800000000.0);
        var result = StoredSessionCodec.Encode(transition.Session);
        Assert.True(JsonNode.DeepEquals(session["spaceDeletions"], result["spaceDeletions"]));
        Assert.Equal(2, result["spaces"]!.AsArray().Count);
        var kept = result["spaces"]!.AsArray().Single(s => JsonNode.DeepEquals(s!["id"], session["spaces"]![0]!["id"]));
        Assert.True(JsonNode.DeepEquals(session["spaces"]![0], kept));
        Assert.False(JsonNode.DeepEquals(result["selectedSpaceID"], kept!["id"]));
        var repaired = StoredSessionMaintenance.Repair(result, 800000000.0);
        Assert.True(JsonNode.DeepEquals(result["spaceDeletions"], repaired["spaceDeletions"]));
        var tombstone = new JsonObject {
            ["id"] = new JsonObject { ["kind"] = "space", ["value"] = fixture.Space.ToString("D") },
            ["spaceID"] = SwiftId(fixture.Space),
            ["version"] = new JsonObject { ["logicalClock"] = 900UL, ["deviceID"] = Guid.NewGuid().ToString("D") },
            ["tombstone"] = new JsonObject { ["reason"] = "explicitDelete", ["deletedAt"] = 800000000.0 }
        };
        var merged = Transition(journal, session.DeepClone(), new JsonArray(tombstone), replacing: false, now: 800000000.0);
        var record = JsonNode.Parse(merged.Journal.Read())!["records"]!.AsArray().Single(r =>
            r!["id"]!["kind"]!.GetValue<string>() == "space" && Guid.Parse(r["id"]!["value"]!.GetValue<string>()) == fixture.Space)!;
        Assert.Equal("explicitDelete", record["tombstone"]!["reason"]!.GetValue<string>());
        Assert.Single(StoredSessionCodec.Encode(merged.Session)["spaceDeletions"]!.AsArray());
    }
    [Theory]
    [InlineData("merge", "space", "explicitDelete", true)]
    [InlineData("replace", "space", "explicitDelete", true)]
    [InlineData("merge", "space", "retention", false)]
    [InlineData("replace", "space", "superseded", false)]
    [InlineData("merge", "tab", "explicitDelete", false)]
    [InlineData("replace", "absent", "explicitDelete", false)]
    public void OnlyAcceptedExplicitSpaceDeletionAuthorizesLocalCleanup(string operation, string kind, string reason, bool expected) {
        var fixture = SavedSession(); var session = Canonical(fixture.Document["session"]!.AsObject());
        var before = Bytes(session);
        var journal = new NativeSyncJournal(Bytes(JournalDocument(SyncTabRecord(fixture.Tab, fixture.Space, 1, Guid.NewGuid()))));
        var incoming = new JsonArray();
        if (kind != "absent") incoming.Add((JsonNode)new JsonObject {
            ["id"] = new JsonObject { ["kind"] = kind, ["value"] = (kind == "space" ? fixture.Space : fixture.Tab).ToString("D") },
            ["spaceID"] = SwiftId(fixture.Space),
            ["version"] = new JsonObject { ["logicalClock"] = 900UL, ["deviceID"] = Guid.NewGuid().ToString("D") },
            ["tombstone"] = new JsonObject { ["reason"] = reason, ["deletedAt"] = 800000000.0 }
        });
        var transition = Transition(journal, session.DeepClone(), incoming, replacing: operation == "replace", now: 800000000.0);
        Assert.Equal(before, Bytes(session));
        var result = StoredSessionCodec.Encode(transition.Session);
        Assert.Equal(expected, result["spaceDeletions"] is JsonArray { Count: 1 });
        if (!expected) return;
        var intent = result["spaceDeletions"]![0]!;
        Assert.True(JsonNode.DeepEquals(session["spaces"]![0]!["profile"]!["id"], intent["profileID"]));
        Assert.Equal(2, result["spaces"]!.AsArray().Count); // Keep one usable Space when the last remote Space is deleted.
        var frozen = result["spaces"]!.AsArray().Single(s => JsonNode.DeepEquals(s!["id"], intent["spaceID"]));
        Assert.True(JsonNode.DeepEquals(session["spaces"]![0], frozen));
        Assert.False(JsonNode.DeepEquals(result["selectedSpaceID"], intent["spaceID"]));
        var tombstone = JsonNode.Parse(transition.Journal.Read())!["records"]!.AsArray().Single(r =>
            r!["id"]!["kind"]!.GetValue<string>() == "space" && Guid.Parse(r["id"]!["value"]!.GetValue<string>()) == fixture.Space)!;
        Assert.Equal("explicitDelete", tombstone["tombstone"]!["reason"]!.GetValue<string>());
    }
}
