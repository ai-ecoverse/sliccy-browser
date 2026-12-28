using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Sessions and records for the sync journal's contract tests, and how the
/// journals and devices under test trade them.
internal static class JournalContractFixtures {
    #region Actions - Names and dates

    /// A date `seconds` after 1970, in the stored format's seconds since 2001.
    internal static double At(double seconds) => seconds - StoredSessionCodec.ReferenceEpochUnixSeconds;

    internal static double HoursAgo(double hours) => DateTimeOffset.UtcNow.AddHours(-hours).ToUnixTimeSeconds();

    /// The identity numbered `value`.
    internal static Guid Fixed(int value) => Guid.Parse($"00000000-0000-0000-0000-{value:x12}");

    /// A record's name in the journal.
    internal static string Name(SyncRecordKind kind, Guid id) => kind.Name + ":" + id.ToString("D");

    /// The name of the record a journal identity `{kind, value}` names.
    internal static string RecordName(JsonNode id) =>
        id["kind"]!.GetValue<string>() + ":" + Guid.Parse(id["value"]!.GetValue<string>()).ToString("D");

    internal static SyncRecordReference Reference(string name) {
        int colon = name.IndexOf(':');
        return new(SyncRecordKind.Named(name[..colon])!, Guid.Parse(name[(colon + 1)..]));
    }

    /// The version a journal record's `{logicalClock, deviceID}` spells.
    internal static SyncVersion SyncVersionOf(JsonNode version) =>
        new(version["logicalClock"]!.GetValue<ulong>(), Guid.Parse(version["deviceID"]!.GetValue<string>()));

    /// `session` as the core writes a session it holds.
    internal static JsonObject Canonical(JsonObject session) => StoredSessionCodec.Encode(StoredSessionCodec.DecodeSession(session));

    /// `record`, in the journal's form, as the cloud transport carries it: its
    /// body in the CloudKit form, at the schema it needs.
    internal static SyncRecord Cloud(JsonObject record) {
        var tombstone = record["tombstone"];
        var version = record["version"]!;
        var body = SyncRecordBody.Read(tombstone ?? record["payload"], tombstone is not null, SyncPayloadForm.Journal);
        return new(SyncRecordKind.Named(record["id"]!["kind"]!.GetValue<string>())!, Guid.Parse(record["id"]!["value"]!.GetValue<string>()),
            StoredSessionCodec.Identity(record["spaceID"]), SyncVersionOf(version), body.Schema, body.Bytes(SyncPayloadForm.Cloud),
            tombstone is not null);
    }

    #endregion

    #region Actions - Sessions

    /// A session in the stored format holding `spaces`.
    internal static JsonObject SessionOf(params JsonObject[] spaces) => new() {
        ["spaces"] = new JsonArray([.. spaces.Select(space => (JsonNode?)space.DeepClone())])
    };

    /// A Space in the stored format.
    internal static JsonObject SpaceOf(Guid id, Guid profile, string name = "Test", string symbol = "sparkles", string accent = "indigo",
        IEnumerable<JsonObject>? tabs = null, IEnumerable<JsonObject>? folders = null) => new() {
            ["id"] = SwiftId(id),
            ["profile"] = new JsonObject { ["id"] = profile.ToString("D").ToUpperInvariant() },
            ["name"] = name,
            ["symbol"] = symbol,
            ["accent"] = accent,
            ["folders"] = new JsonArray([.. (folders ?? []).Select(folder => (JsonNode?)folder)]),
            ["tabs"] = new JsonArray([.. (tabs ?? []).Select(tab => (JsonNode?)tab)]),
            ["splitGroups"] = new JsonArray(),
            ["archivedTabs"] = new JsonArray(),
            ["history"] = new JsonArray()
        };

    /// A tab in the stored format, active `activated` seconds after 1970.
    internal static JsonObject TabOf(Guid id, string title = "Example", string? url = "https://example.com", string symbol = "globe",
        string placement = "current", Guid? folder = null, Guid? split = null, double activated = 100, double? positioned = null) {
        var tab = new JsonObject { ["id"] = SwiftId(id), ["title"] = title, ["symbol"] = symbol, ["placement"] = placement };
        if (url is not null) tab["url"] = url;
        if (folder is { } parent) tab["folderID"] = SwiftId(parent);
        if (split is { } group) tab["splitGroupID"] = SwiftId(group);
        tab["lastActivatedAt"] = At(activated);
        if (positioned is { } moved) tab["positionModifiedAt"] = At(moved);
        return tab;
    }

    /// A native view's tab in the stored format.
    internal static JsonObject NativeTabOf(Guid id, string kind, string title, string placement = "current") => new() {
        ["id"] = SwiftId(id),
        ["title"] = title,
        ["nativeContent"] = new JsonObject { ["kind"] = kind },
        ["symbol"] = "gearshape",
        ["placement"] = placement,
        ["lastActivatedAt"] = At(100)
    };

    /// A folder in the stored format.
    internal static JsonObject FolderOf(Guid id, string title, string symbol = "folder", Guid? parent = null, string location = "saved") {
        var folder = new JsonObject { ["id"] = SwiftId(id), ["title"] = title, ["symbol"] = symbol, ["location"] = location };
        if (parent is { } container) folder["parentID"] = SwiftId(container);
        return folder;
    }

    /// `tab` archived `at` seconds after 1970 for the stored `reason`, a
    /// deletion when `origin` names where it was deleted.
    internal static JsonObject ArchivedOf(JsonObject tab, double at, string reason = "closed", string? origin = null) {
        var archived = new JsonObject { ["tab"] = tab.DeepClone(), ["archivedAt"] = At(at), ["reason"] = reason };
        if (origin is not null) archived["deletionOrigin"] = origin;
        return archived;
    }

    /// A visit in the stored format.
    internal static JsonObject VisitOf(Guid id, string path, double first = 10, double last = 20, int count = 1) => new() {
        ["id"] = id.ToString("D").ToUpperInvariant(),
        ["url"] = "https://example.com/" + path,
        ["title"] = path,
        ["firstVisitedAt"] = At(first),
        ["lastVisitedAt"] = At(last),
        ["visitCount"] = count
    };

    /// A session of one Space with one current web tab, identities and dates
    /// fixed unless named.
    internal static JsonObject OneSpaceSession(Guid? space = null, Guid? profile = null, Guid? tab = null, double activated = 100) =>
        SessionOf(SpaceOf(space ?? Fixed(100), profile ?? Fixed(101), tabs: [TabOf(tab ?? Fixed(102), activated: activated)]));

    /// A session of one Space with `count` current web tabs in order.
    internal static JsonObject CurrentTabSession(int count) => SessionOf(SpaceOf(Fixed(700), Fixed(799), "Ordered", "list.number",
        tabs: Enumerable.Range(0, count).Select(index =>
            TabOf(Fixed(701 + index), $"Tab {index}", $"https://example.com/{index}", activated: 100 + index))));

    /// A session of one Space whose current tabs carry the memberships named,
    /// in order.
    internal static JsonObject SplitSession(IReadOnlyList<Guid?> memberships, Guid? space = null, double? positioned = null) =>
        SessionOf(SpaceOf(space ?? Fixed(1_100), Fixed(1_119), "Split", "rectangle.split.2x1",
            tabs: memberships.Select((group, index) => TabOf(Fixed(1_101 + index), $"Split {index}", $"https://example.com/split/{index}",
                split: group, activated: 100 + index, positioned: positioned))));

    /// The first Space of `session`.
    internal static JsonObject FirstSpace(JsonObject session) => session["spaces"]![0]!.AsObject();

    /// The Space of `session` with identity `id`, or null.
    internal static JsonObject? SpaceIn(JsonObject session, Guid id) =>
        session["spaces"]!.AsArray().Select(space => space!.AsObject()).SingleOrDefault(space => SpaceId(space) == id);

    /// The identities of `items`, each a stored record with an `id`.
    internal static Guid[] Ids(JsonNode? items) => [.. (items?.AsArray() ?? []).Select(item => StoredSessionCodec.Identity(item!["id"]))];

    /// The identities of the tabs `archive` holds.
    internal static Guid[] ArchivedIds(JsonNode? archive) =>
        [.. (archive?.AsArray() ?? []).Select(item => StoredSessionCodec.Identity(item!["tab"]!["id"]))];

    /// A session of one Space that archives open tabs as `cleanup` says,
    /// holding `tabs`, last used `activated` seconds after 1970.
    internal static JsonObject CleanupSession(Guid space, CurrentTabCleanup cleanup, double activated, params Guid[] tabs) {
        var held = SpaceOf(space, Fixed(1_589), tabs: tabs.Select(tab => TabOf(tab, url: $"https://example.com/{tab:N}", activated: activated)));
        held["browsingPreferences"] = StoredSessionCodec.Encode(
            StoredSessionCodec.DefaultBrowsingPreferences with { CurrentTabCleanup = cleanup });
        return SessionOf(held);
    }

    /// A Group of the current tabs in the stored format.
    internal static JsonObject GroupOf(Guid id, string title = "Trip") {
        var group = FolderOf(id, title, location: "current");
        group["isGroup"] = true;
        return group;
    }

    /// `space`, a Space in the stored format, as a Sub-Space of `primary`, which
    /// browses with `profile`, as someone chose `at` seconds after 1970.
    internal static JsonObject Joined(JsonObject space, Guid primary, Guid profile, double at) {
        space["primarySpaceID"] = SwiftId(primary);
        space["sharedProfileID"] = profile.ToString("D").ToUpperInvariant();
        space["membershipModifiedAt"] = At(at);
        return space;
    }

    /// A session of one Space that keeps its history and archive for
    /// `retention` and holds a visit and an archived tab 31 days old.
    internal static JsonObject SessionKeepingRecords(Guid space, Guid visit, Guid archived, DataRetention retention) {
        double old = HoursAgo(24 * 31);
        var held = SpaceOf(space, Fixed(1_749), tabs: [TabOf(Fixed(1_750))]);
        held["browsingPreferences"] = StoredSessionCodec.Encode(StoredSessionCodec.DefaultBrowsingPreferences with {
            CurrentTabCleanup = CurrentTabCleanup.Never,
            DataRetention = new(retention, retention, DataRetention.Forever)
        });
        held["history"] = new JsonArray(VisitOf(visit, "old", first: old, last: old));
        held["archivedTabs"] = new JsonArray(ArchivedOf(TabOf(archived), old));
        return SessionOf(held);
    }

    /// `space`, a Space in the stored format, asking the device owner first,
    /// as someone chose 100 seconds after 1970.
    internal static JsonObject Locked(JsonObject space) {
        space["accessPolicy"] = "deviceOwnerAuthentication";
        space["accessPolicyModifiedAt"] = At(100);
        return space;
    }

    #endregion

    #region Actions - Records

    /// A record in the journal's form, as a device `device` wrote `payload`, a
    /// value of `kind`, at `clock`.
    internal static JsonObject SavedRecord(SyncRecordKind kind, JsonObject value, ulong clock, Guid device) {
        var identity = kind == SyncRecordKind.Archive ? value["tab"]! : value;
        var id = StoredSessionCodec.Identity(identity["id"]);
        var space = kind == SyncRecordKind.Space ? id : StoredSessionCodec.Identity(identity["spaceID"]);
        return new() {
            ["id"] = new JsonObject { ["kind"] = kind.Name, ["value"] = id.ToString("D").ToUpperInvariant() },
            ["spaceID"] = SwiftId(space),
            ["version"] = new JsonObject { ["logicalClock"] = clock, ["deviceID"] = device.ToString("D").ToUpperInvariant() },
            ["payload"] = new JsonObject { ["type"] = kind.Name, ["value"] = value.DeepClone() }
        };
    }

    /// A tombstone in the journal's form.
    internal static JsonObject TombstoneRecord(SyncRecordKind kind, Guid id, Guid space, ulong clock, Guid device,
        SyncDeletionReason reason, double deletedAt) => new() {
            ["id"] = new JsonObject { ["kind"] = kind.Name, ["value"] = id.ToString("D").ToUpperInvariant() },
            ["spaceID"] = SwiftId(space),
            ["version"] = new JsonObject { ["logicalClock"] = clock, ["deviceID"] = device.ToString("D").ToUpperInvariant() },
            ["tombstone"] = new JsonObject { ["reason"] = reason.Name, ["deletedAt"] = At(deletedAt) }
        };

    /// A Space payload value of the first Space of `session`, as a device that
    /// synced it wrote it.
    internal static JsonObject SpaceValue(JsonObject space, string orderToken = "a") => new() {
        ["id"] = space["id"]!.DeepClone(),
        ["profileID"] = space["profile"]!["id"]!.DeepClone(),
        ["name"] = space["name"]!.DeepClone(),
        ["symbol"] = space["symbol"]!.DeepClone(),
        ["accent"] = space["accent"]!.DeepClone(),
        ["orderToken"] = orderToken
    };

    /// A tab payload value of `tab`, a tab in the stored format, in `space`.
    internal static JsonObject TabValue(JsonObject tab, Guid space, string orderToken = "a") {
        var value = new JsonObject {
            ["id"] = tab["id"]!.DeepClone(),
            ["spaceID"] = SwiftId(space),
            ["title"] = tab["title"]!.DeepClone(),
            ["symbol"] = tab["symbol"]!.DeepClone(),
            ["placement"] = tab["placement"]!.DeepClone(),
            ["orderToken"] = orderToken,
            ["lastActivatedAt"] = tab["lastActivatedAt"]!.DeepClone()
        };
        foreach (string field in new[] { "url", "folderID", "positionModifiedAt" })
            if (tab[field] is { } member) value[field] = member.DeepClone();
        return value;
    }

    /// `record` with its payload value edited by `edit`, written at `clock` by `device`.
    internal static JsonObject Edited(JsonObject record, ulong clock, Guid device, Action<JsonObject> edit) {
        var copy = record.DeepClone().AsObject();
        edit(copy["payload"]!["value"]!.AsObject());
        copy["version"] = new JsonObject { ["logicalClock"] = clock, ["deviceID"] = device.ToString("D").ToUpperInvariant() };
        return copy;
    }

    /// The date a record member holds, in seconds after 1970.
    internal static double Unix(JsonNode? date) => date!.GetValue<double>() + StoredSessionCodec.ReferenceEpochUnixSeconds;

    /// Both journals hold the same records, each equivalent as every client reads it.
    internal static void AssertSameRecords(JournalUnderTest first, JournalUnderTest second) {
        var (a, b) = (first.Records, second.Records);
        Assert.Equal(a.Count, b.Count);
        for (int index = 0; index < a.Count; index++) Assert.True(SameRecord(a[index], b[index]), $"{RecordName(a[index]["id"]!)} differs");
    }

    /// Whether two records in the journal's form are the same record at the
    /// same version, carrying what every client reads the same way: a record
    /// the cloud brought holds the defaults its reader filled in.
    internal static bool SameRecord(JsonObject? first, JsonObject? second) {
        if (first is null || second is null) return first is null && second is null;
        JsonNode Body(JsonObject record) => SyncRecordBody.Read(record["tombstone"] ?? record["payload"], record["tombstone"] is not null,
            SyncPayloadForm.Journal).Write(SyncPayloadForm.Cloud);
        return NativeSyncEvaluator.Equivalent(first["id"], second["id"]) && NativeSyncEvaluator.Equivalent(first["spaceID"], second["spaceID"])
            && NativeSyncEvaluator.Equivalent(first["version"], second["version"]) && NativeSyncEvaluator.Equivalent(Body(first), Body(second));
    }

    /// The split a tab or tab record names, or null.
    internal static Guid? SplitOf(JsonNode tab) => StoredSessionCodec.OptionalIdentity(tab["splitGroupID"]);

    /// Why `device` deleted the record of `kind` with identity `id`, or null
    /// when it holds the record or never had one.
    internal static string? DeletionReason(SyncingDevice device, SyncRecordKind kind, Guid id) =>
        device.Journal.Record(kind, id)?["tombstone"]?["reason"]!.GetValue<string>();

    #endregion

    #region Actions - Exchanging records

    /// A journal of the device numbered by its argument that has merged what
    /// the cloud holds of `session`, staged by the device `seed` names.
    internal static Func<int, JournalUnderTest> CloudHolding(JsonObject session, int seed) {
        var cloud = new JournalUnderTest(Fixed(seed));
        cloud.Stage(session, at: 500);
        return device => {
            var journal = new JournalUnderTest(Fixed(device));
            journal.Merge(cloud.Records);
            journal.MarkUploaded();
            return journal;
        };
    }

    /// `journal` with its clock moved `by` past the cloud's, as a device's
    /// own edits move it, so what it stages next is newer than anything the
    /// cloud holds. The record it learns this from is one it already holds.
    internal static JournalUnderTest ClockAhead(JournalUnderTest journal, int by) {
        var newer = journal.Records[0].DeepClone().AsObject();
        newer["version"] = new JsonObject { ["logicalClock"] = journal.Clock + (ulong)by, ["deviceID"] = Fixed(1_399).ToString("D").ToUpperInvariant() };
        journal.Merge(newer);
        return journal;
    }

    /// The records `journal` waits to upload.
    internal static IEnumerable<JsonObject> Pending(JournalUnderTest journal) {
        var pending = journal.Pending;
        return [.. journal.Records.Where(record => pending.Contains(RecordName(record["id"]!)))];
    }

    /// Trades what each device waits to upload until neither waits, as the
    /// cloud carries it, a few rounds at most.
    internal static void Settle(SyncingDevice first, SyncingDevice second) {
        for (var round = 0; round < 4; round++) {
            var (fromFirst, fromSecond) = (Pending(first.Journal).ToArray(), Pending(second.Journal).ToArray());
            if (fromFirst.Length == 0 && fromSecond.Length == 0) return;
            first.MarkUploaded();
            second.MarkUploaded();
            if (fromSecond.Length > 0) first.Merge(fromSecond);
            if (fromFirst.Length > 0) second.Merge(fromFirst);
        }
        var (left, right) = (first.Journal.Pending, second.Journal.Pending);
        if (left.Count == 0 && right.Count == 0) return;
        Assert.Fail($"The devices still write after four rounds: [{string.Join(", ", left)}] and [{string.Join(", ", right)}].");
    }

    /// Merges `first` then `second` into one journal and `second` then `first`
    /// into another, asserts both hold the same records, and answers the value
    /// they resolved for the record of `kind` with identity `id`.
    internal static JsonObject ConvergedValue(SyncRecordKind kind, Guid id, JsonObject first, JsonObject second) {
        var forward = new JournalUnderTest(Fixed(9_001));
        var backward = new JournalUnderTest(Fixed(9_002));
        forward.Merge(first);
        forward.Merge(second);
        backward.Merge(second);
        backward.Merge(first);
        AssertSameRecords(forward, backward);
        return forward.Value(kind, id)!;
    }

    /// Asserts that `device` holds each of `tabs` open in `space`, and none of
    /// them in its archive.
    internal static void AssertOpen(SyncingDevice device, Guid space, params Guid[] tabs) {
        var held = SpaceIn(device.Session, space)!;
        Assert.Empty(tabs.Except(Ids(held["tabs"])));
        Assert.Empty(tabs.Intersect(ArchivedIds(held["archivedTabs"])));
    }

    /// Asserts that `device` holds `tab` in the archive of `space` and not open.
    internal static void AssertArchived(SyncingDevice device, Guid space, Guid tab) {
        var held = SpaceIn(device.Session, space)!;
        Assert.DoesNotContain(tab, Ids(held["tabs"]));
        Assert.Contains(tab, ArchivedIds(held["archivedTabs"]));
    }

    #endregion
}
