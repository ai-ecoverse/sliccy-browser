using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// What a synced field a later build added keeps where an earlier build could
/// not hold it, in a session that build saved and in a copy it wrote, and how
/// a later build clears one.
public sealed class AddedFieldSyncTests {
    #region Actions - Tests

    /// An earlier build kept a group's Tidy mark in its journal, as it keeps
    /// any member it does not know, but saved the group without it. Updating
    /// takes the mark from the journal, so the group uploads nothing it did
    /// not change and still merges a peer's edit, and deleting it still
    /// deletes it on the peer.
    [Fact]
    public void AnUpdateTakesATidyMarkTheEarlierSessionKeptOnlyInItsJournal() {
        var (space, folder, first, second, loose) = (Fixed(1_820), Fixed(1_821), Fixed(1_822), Fixed(1_823), Fixed(1_824));
        var edited = GroupOf(folder, "Reading list");
        edited["isCollapsed"] = true;
        edited["collapseModifiedAt"] = At(900);
        var legacy = SessionOf(SpaceOf(space, Fixed(1_825), folders: [edited], tabs: [
            TabOf(first, folder: folder), TabOf(second, folder: folder), TabOf(loose)
        ]));
        var synced = legacy.DeepClone().AsObject();
        SpaceIn(synced, space)!["folders"]![0]!["madeByTidy"] = true;
        var acknowledged = new JournalUnderTest(Fixed(1_826));
        acknowledged.Stage(synced);
        acknowledged.MarkUploaded();
        using var directory = new StorageDirectory();
        WriteStoredFile(directory.File, Canonical(legacy), acknowledged.Document);
        using var peer = new SyncingDevice(synced, Fixed(1_827));
        peer.MarkUploaded();
        peer.Edit(workspace => new RenameTab(workspace, space, loose, "From the peer"));

        using var app = new CrestApp(new AppConfiguration(directory.Path, DevicePlatform.Desktop));
        var (upgraded, opened) = TestWorkspaces.OpenStored(app);
        Assert.True(Assert.Single(opened.OfType<WorkspaceOpened>().Single().Session.Spaces.Single().Folders).MadeByTidy);
        app.SettleSync();
        app.Send(new MergeSyncRecords([.. Pending(peer.Journal).Select(Cloud)]));

        var stored = StoredSessionCodec.DecodeSession(StoredCore(StoredParts(directory.File))).Spaces.Single();
        var restored = Assert.Single(stored.Folders);
        Assert.Equal((folder, "Reading list", true, true), (restored.Id, restored.Title, restored.IsCollapsed, restored.MadeByTidy));
        Assert.Equal([first, second], stored.Tabs.Where(tab => tab.FolderId == folder).Select(tab => tab.Id));
        Assert.Equal("From the peer", stored.Tabs.Single(tab => tab.Id == loose).CustomTitle);
        Assert.DoesNotContain(new SyncRecordReference(SyncRecordKind.Folder, folder), app.Query(new PendingUploads()).Records);

        app.Send(new DeleteFolder(upgraded, space, folder));
        app.SettleSync();
        var deletion = new JournalUnderTest(app.StoredSync!.Snapshot);
        Assert.NotNull(deletion.Record(SyncRecordKind.Folder, folder)!["tombstone"]);
        var after = SpaceIn(peer.Merge(Pending(deletion)), space)!;
        Assert.Empty(after["folders"]!.AsArray());
        Assert.Equal(3, after["tabs"]!.AsArray().Count);
    }

    /// An earlier build saved a split without the ways it shows that a later
    /// build added, which its journal kept. Updating takes them from the
    /// journal, so the Space uploads nothing it did not change, while an edit
    /// the session holds from after the journal's stays.
    [Fact]
    public void AnUpdateTakesHowASplitShowsFromTheJournal() {
        var (space, arrived, edited) = (Fixed(1_880), Fixed(1_881), Fixed(1_882));
        JsonObject Session(params JsonObject[] splits) {
            var session = SessionOf(SpaceOf(space, Fixed(1_883), tabs: [
                .. new[] { arrived, arrived, edited, edited }.Select((split, index) => {
                    var tab = TabOf(Fixed(1_884 + index));
                    tab["splitGroupID"] = SwiftId(split);
                    return tab;
                })
            ]));
            SpaceIn(session, space)!["splitGroups"] = new JsonArray(splits);
            return session;
        }
        JsonObject Shown(Guid split, bool compact, bool icons, double at) => new() {
            ["id"] = SwiftId(split),
            ["customTitle"] = "Pair",
            ["titleModifiedAt"] = At(100),
            ["isCompact"] = compact,
            ["compactModifiedAt"] = At(at),
            ["isCollapsedToIcons"] = icons,
            ["iconCollapseModifiedAt"] = At(at)
        };
        var journal = new JournalUnderTest(Fixed(1_890));
        journal.Stage(Session(Shown(arrived, compact: true, icons: true, at: 500), Shown(edited, compact: true, icons: true, at: 500)));
        journal.MarkUploaded();
        var plain = new JsonObject { ["id"] = SwiftId(arrived), ["customTitle"] = "Pair", ["titleModifiedAt"] = At(100) };
        var legacy = Canonical(Session(plain, Shown(edited, compact: false, icons: false, at: 600)));
        legacy["syncedFieldsVersion"] = 1;
        using var directory = new StorageDirectory();
        WriteStoredFile(directory.File, legacy, journal.Document);

        using var app = new CrestApp(new AppConfiguration(directory.Path, DevicePlatform.Desktop));
        var splits = TestWorkspaces.OpenStored(app).Answer.OfType<WorkspaceOpened>().Single().Session.Spaces.Single().SplitGroups;

        Assert.Equal([(arrived, "Pair", true, true), (edited, "Pair", false, false)],
            splits.Select(split => (split.Id, split.CustomTitle, split.IsCompact, split.IsCollapsedToIcons)));
        app.SettleSync();
        var staged = new JournalUnderTest(app.StoredSync!.Snapshot).Value(SyncRecordKind.Space, space)!["splitGroups"]!.AsArray();
        Assert.Equal([true, false], staged.Select(split => split!["isCompact"]!.GetValue<bool>()));
    }

    /// Updating takes a Tidy mark from the journal only for a group the earlier
    /// session still holds: not for one it deleted, or moved to another Space,
    /// before the journal staged that, nor from a tombstone, and it never
    /// brings back a group the session lacks.
    [Fact]
    public void AnUpdateGivesATidyMarkOnlyToAGroupTheSessionStillHolds() {
        var (space, other, kept, deleted, moved, buried, copy) =
            (Fixed(1_840), Fixed(1_841), Fixed(1_842), Fixed(1_843), Fixed(1_844), Fixed(1_845), Fixed(1_846));
        var (first, second, third, fourth) = (Fixed(1_847), Fixed(1_848), Fixed(1_849), Fixed(1_850));
        var (profile, otherProfile) = (Fixed(1_851), Fixed(1_852));
        JsonObject Tidied(Guid id, string title) {
            var group = GroupOf(id, title);
            group["madeByTidy"] = true;
            return group;
        }
        var journal = new JournalUnderTest(Fixed(1_853));
        journal.Stage(SessionOf(
            SpaceOf(space, profile, folders: [Tidied(kept, "Kept"), Tidied(deleted, "Deleted"), Tidied(moved, "Moved"), Tidied(buried, "Buried")],
                tabs: [TabOf(first, folder: kept), TabOf(second, folder: deleted), TabOf(third, folder: moved), TabOf(fourth, folder: buried)]),
            SpaceOf(other, otherProfile, "Other")));
        journal.MarkUploaded();
        var record = journal.Record(SyncRecordKind.Folder, buried)!;
        journal.Merge(new JsonObject {
            ["id"] = record["id"]!.DeepClone(),
            ["spaceID"] = record["spaceID"]!.DeepClone(),
            ["tombstone"] = new JsonObject { ["reason"] = "explicitDelete", ["deletedAt"] = 800000060.0 },
            ["version"] = Version(journal.Clock + 1, Fixed(1_854))
        });
        Assert.NotNull(journal.Record(SyncRecordKind.Folder, buried)!["tombstone"]);
        var legacy = SessionOf(
            SpaceOf(space, profile, folders: [GroupOf(kept, "Kept")], tabs: [TabOf(first, folder: kept)]),
            SpaceOf(other, otherProfile, "Other", folders: [GroupOf(copy, "Moved")], tabs: [TabOf(third, folder: copy)]));
        using var directory = new StorageDirectory();
        WriteStoredFile(directory.File, Canonical(legacy), journal.Document);

        using var app = new CrestApp(new AppConfiguration(directory.Path, DevicePlatform.Desktop));
        var spaces = TestWorkspaces.OpenStored(app).Answer.OfType<WorkspaceOpened>().Single().Session.Spaces;
        Assert.Equal([(kept, true)], spaces.Single(held => held.Id == space).Folders.Select(folder => (folder.Id, folder.MadeByTidy)));
        Assert.Equal([(copy, false)], spaces.Single(held => held.Id == other).Folders.Select(folder => (folder.Id, folder.MadeByTidy)));
    }

    /// A session saved without a journal opens as it was saved, and so does
    /// one saved at the current synced fields version, which keeps its Tidy
    /// marks itself, whatever its journal holds.
    [Fact]
    public void ASessionWithoutAJournalOrSavedWithItsTidyMarksTakesNone() {
        var (space, group, first) = (Fixed(1_855), Fixed(1_856), Fixed(1_857));
        var session = Canonical(SessionOf(SpaceOf(space, Fixed(1_858), folders: [GroupOf(group, "Kept")], tabs: [TabOf(first, folder: group)])));
        var synced = session.DeepClone().AsObject();
        SpaceIn(synced, space)!["folders"]![0]!["madeByTidy"] = true;
        var journal = new JournalUnderTest(Fixed(1_859));
        journal.Stage(synced);
        journal.MarkUploaded();
        var current = session.DeepClone().AsObject();
        current["syncedFieldsVersion"] = StoredSessionCodec.SyncedFieldsVersion;
        bool OpensMarked(JsonObject core, JsonObject? stored) {
            using var directory = new StorageDirectory();
            WriteStoredFile(directory.File, core, stored);
            using var app = new CrestApp(new AppConfiguration(directory.Path, DevicePlatform.Desktop));
            var spaces = TestWorkspaces.OpenStored(app).Answer.OfType<WorkspaceOpened>().Single().Session.Spaces;
            return Assert.Single(spaces.Single().Folders).MadeByTidy;
        }

        Assert.True(OpensMarked(session, journal.Document));
        Assert.False(OpensMarked(session, null));
        Assert.False(OpensMarked(current, journal.Document));
    }

    /// A build that never held a group's Tidy mark renames the group and
    /// writes it without the mark, which says nothing of it, so the merge
    /// keeps the mark this device holds. A folder that build wrote stays as it
    /// wrote it, rather than uploading again only to spell the mark, and that
    /// build's explicit deletion still deletes the group.
    [Fact]
    public void ACopyAnEarlierBuildWroteWithoutTheTidyMarkKeepsIt() {
        var (space, group, plain, first, second, profile) = (Fixed(1_830), Fixed(1_831), Fixed(1_832), Fixed(1_833), Fixed(1_834), Fixed(1_835));
        var earlier = Fixed(1_836);
        JsonObject Session(params JsonObject[] folders) {
            var tidied = GroupOf(group, "Reading list");
            tidied["madeByTidy"] = true;
            return SessionOf(SpaceOf(space, profile, folders: [tidied, .. folders], tabs: [TabOf(first, folder: group), TabOf(second, folder: group)]));
        }
        using var device = new SyncingDevice(Session(), Fixed(1_837));
        device.MarkUploaded();
        var earlierJournal = new JournalUnderTest(earlier);
        earlierJournal.Stage(Session(FolderOf(plain, "Recipes")));
        var renamed = WrittenEarlier(device.Journal.Record(SyncRecordKind.Folder, group)!, device.Journal.Clock + 1, earlier);
        renamed["payload"]!["value"]!["title"] = "Lisbon";

        var folders = SpaceIn(device.Merge(renamed, WrittenEarlier(earlierJournal.Record(SyncRecordKind.Folder, plain)!, 1, earlier)), space)!["folders"]!
            .AsArray().Select(folder => StoredSessionCodec.DecodeFolder(folder!)).ToArray();
        Assert.Equal([(group, "Lisbon", true), (plain, "Recipes", false)],
            folders.OrderBy(folder => folder.Id).Select(folder => (folder.Id, folder.Title, folder.MadeByTidy)));
        device.Edit(workspace => new RenameTab(workspace, space, first, "Elsewhere"));
        Assert.Contains(Name(SyncRecordKind.Folder, group), device.Journal.Pending);
        Assert.DoesNotContain(Name(SyncRecordKind.Folder, plain), device.Journal.Pending);
        Assert.Null(device.Journal.Value(SyncRecordKind.Folder, plain)!["madeByTidy"]);

        var deleted = new JsonObject {
            ["id"] = renamed["id"]!.DeepClone(),
            ["spaceID"] = renamed["spaceID"]!.DeepClone(),
            ["tombstone"] = new JsonObject { ["reason"] = "explicitDelete", ["deletedAt"] = 800000060.0 },
            ["version"] = Version(device.Journal.Clock + 1, earlier)
        };
        var after = SpaceIn(device.Merge(deleted), space)!;
        Assert.Equal([plain], after["folders"]!.AsArray().Select(folder => StoredSessionCodec.DecodeFolder(folder!).Id));
        Assert.Equal(2, after["tabs"]!.AsArray().Count);
    }

    /// A later build that clears a group's Tidy mark writes it cleared, which
    /// a merge takes over the mark this device holds, as it takes any field
    /// the winner changed. This build writes the cleared mark too, so the
    /// copy it writes next carries the clear.
    [Fact]
    public void ACopyThatClearsTheTidyMarkClearsIt() {
        var (space, group, first, second) = (Fixed(1_865), Fixed(1_866), Fixed(1_867), Fixed(1_868));
        var tidied = GroupOf(group, "Reading list");
        tidied["madeByTidy"] = true;
        using var device = new SyncingDevice(SessionOf(SpaceOf(space, Fixed(1_869), folders: [tidied],
            tabs: [TabOf(first, folder: group), TabOf(second, folder: group)])), Fixed(1_870));
        device.MarkUploaded();
        var cleared = device.Journal.Record(SyncRecordKind.Folder, group)!.DeepClone().AsObject();
        cleared["payload"]!["value"]!["madeByTidy"] = false;
        cleared["version"] = Version(device.Journal.Clock + 1, Fixed(1_871));

        Assert.False(StoredSessionCodec.DecodeFolder(Assert.Single(SpaceIn(device.Merge(cleared), space)!["folders"]!.AsArray())).MadeByTidy);
        Assert.DoesNotContain(Name(SyncRecordKind.Folder, group), device.Journal.Pending);
        device.Edit(workspace => new RenameFolder(workspace, space, group, "Porto"));
        Assert.False(device.Journal.Value(SyncRecordKind.Folder, group)!["madeByTidy"]!.GetValue<bool>());
        Assert.Contains(Name(SyncRecordKind.Folder, group), device.Journal.Pending);
    }

    /// A member a later build added that this one does not know, kept in the
    /// journal's record of a folder, at the top of its value and in its color,
    /// rides on the copy this device writes when it edits the folder, and an
    /// edit elsewhere leaves the record alone.
    [Fact]
    public void AMemberThisBuildDoesNotKnowSurvivesALocalEdit() {
        var (space, folder, other) = (Fixed(1_875), Fixed(1_876), Fixed(1_877));
        var colored = FolderOf(folder, "Lisbon");
        colored["color"] = new JsonObject { ["red"] = 0.2, ["green"] = 0.4, ["blue"] = 0.6, ["alpha"] = 1.0 };
        var session = SessionOf(SpaceOf(space, Fixed(1_878), folders: [colored, FolderOf(other, "Porto")]));
        var staged = new JournalUnderTest(Fixed(1_879));
        staged.Stage(session);
        staged.MarkUploaded();
        var document = staged.Document;
        var value = document["records"]!.AsArray().Select(record => record!.AsObject())
            .Single(record => RecordName(record["id"]!) == Name(SyncRecordKind.Folder, folder))["payload"]!["value"]!.AsObject();
        value["futureNote"] = "kept";
        value["color"]!["futureShade"] = 0.5;
        using var device = new SyncingDevice(session, new JournalUnderTest(new NativeSyncJournal(document)));

        device.Edit(workspace => new RenameFolder(workspace, space, other, "Faro"));
        Assert.DoesNotContain(Name(SyncRecordKind.Folder, folder), device.Journal.Pending);
        device.Edit(workspace => new RenameFolder(workspace, space, folder, "Sintra"));
        var held = device.Journal.Value(SyncRecordKind.Folder, folder)!;
        Assert.Equal(("Sintra", "kept", 0.5),
            (held["title"]!.GetValue<string>(), held["futureNote"]!.GetValue<string>(), held["color"]!["futureShade"]!.GetValue<double>()));
        Assert.Contains(Name(SyncRecordKind.Folder, folder), device.Journal.Pending);
    }

    #endregion

    #region Actions - Fixtures

    /// A copy of `record` that a build before the Tidy mark wrote at `clock`
    /// on `device`: without the mark.
    private static JsonObject WrittenEarlier(JsonObject record, ulong clock, Guid device) {
        var copy = record.DeepClone().AsObject();
        copy["payload"]!["value"]!.AsObject().Remove("madeByTidy");
        copy["version"] = Version(clock, device);
        return copy;
    }

    /// A record's version at `clock` on `device`.
    private static JsonObject Version(ulong clock, Guid device) =>
        new() { ["logicalClock"] = clock, ["deviceID"] = device.ToString("D").ToUpperInvariant() };

    #endregion
}
