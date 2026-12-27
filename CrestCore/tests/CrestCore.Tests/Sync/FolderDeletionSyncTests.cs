using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;

namespace CrestCore.Tests;

/// What two devices keep when a folder is deleted on one while the other
/// files a tab into it, or once the deletion is taken back.
public sealed class FolderDeletionSyncTests {
    /// A saved folder archived with its tabs goes from every device, and one
    /// that already took the deletion holds them again once it is undone.
    [Fact]
    public void ASavedFolderArchivedOnOneDeviceComesBackOnBothOnceThatIsUndone() {
        var (space, folder, nested, held, open) = (Fixed(1_380), Fixed(1_381), Fixed(1_382), Fixed(1_383), Fixed(1_384));
        var start = SessionOf(SpaceOf(space, Fixed(1_398), "Trip", "airplane",
            folders: [FolderOf(folder, "Plans"), FolderOf(nested, "Later", parent: folder)],
            tabs: [
                TabOf(held, "Inside", "https://example.com/inside", folder: nested, placement: "saved", activated: 500),
                TabOf(open, "Outside", "https://example.com/outside", activated: 500)
            ]));
        var merged = CloudHolding(start, 1_385);
        using var archiving = new SyncingDevice(start, merged(1_386));
        using var other = new SyncingDevice(start, merged(1_387));
        var window = archiving.Open(space, open);
        var archive = Guid.NewGuid();

        archiving.Edit(workspace => new CloseTabs(workspace, window, space, new([], [folder], [held]), archive));
        Settle(archiving, other);
        Assert.Empty(SpaceIn(other.Session, space)!["folders"]!.AsArray());
        archiving.Edit(workspace => new RestoreClearedTabs(workspace, window, space, archive));
        Settle(archiving, other);

        foreach (var session in new[] { archiving.Session, other.Session }) {
            var kept = SpaceIn(session, space)!;
            var folders = kept["folders"]!.AsArray().ToDictionary(item => (string)item!["title"]!, item => item!);
            var tab = Assert.Single(kept["tabs"]!.AsArray(), item => (string)item!["title"]! == "Inside")!;
            Assert.Equal(StoredSessionCodec.Identity(folders["Later"]["id"]), StoredSessionCodec.Identity(tab["folderID"]));
            Assert.Equal(StoredSessionCodec.Identity(folders["Plans"]["id"]), StoredSessionCodec.Identity(folders["Later"]["parentID"]));
        }
    }

    /// The person deletes a folder of the open tabs on one device, which keeps
    /// its tabs, while another device files a second tab into it. Both devices
    /// end without the folder and with both tabs at the top level.
    [Fact]
    public void AFolderDeletedWhileAnotherDeviceFiledATabInItKeepsThatTabOnBoth() {
        var (space, folder, held, filed) = (Fixed(1_390), Fixed(1_391), Fixed(1_392), Fixed(1_393));
        var start = SessionOf(SpaceOf(space, Fixed(1_398), "Trip", "airplane", folders: [FolderOf(folder, "Plain", location: "current")],
            tabs: [
                TabOf(Fixed(1_397), "Pinned", "https://example.com/pinned", placement: "pinned", activated: 500),
                TabOf(held, "Inside", "https://example.com/inside", folder: folder, activated: 500),
                TabOf(filed, "Outside", "https://example.com/outside", activated: 500)
            ]));
        var merged = CloudHolding(start, 1_394);
        using var filing = new SyncingDevice(start, merged(1_395));
        using var deleting = new SyncingDevice(start, merged(1_396));

        filing.Edit(workspace => new MoveTab(workspace, space, filed, TabPlacement.Current, folder, null, LeavesSplit: false));
        deleting.Edit(workspace => new DeleteFolder(workspace, space, folder));
        Settle(filing, deleting);

        foreach (var session in new[] { filing.Session, deleting.Session }) {
            var kept = SpaceIn(session, space)!;
            Assert.Empty(kept["folders"]!.AsArray());
            var tabs = kept["tabs"]!.AsArray().ToDictionary(tab => StoredSessionCodec.Identity(tab!["id"]), tab => tab!);
            Assert.True(tabs.ContainsKey(held) && tabs.ContainsKey(filed));
            Assert.Null(tabs[filed]["folderID"]);
        }
    }

    /// A device that hears a folder was deleted moves the tab it holds there to
    /// the top level, dated a moment after that tab's copy was placed. A move
    /// of the tab into a Group that another device made later, arriving in a
    /// later batch, still wins, and the tab lands in the Group.
    [Fact]
    public void ATabMovedOutOfADeletedFolderLosesToALaterMoveElsewhere() {
        var (space, folder, group, tab, other) = (Fixed(1_430), Fixed(1_431), Fixed(1_432), Fixed(1_433), Fixed(1_434));
        JsonObject Session(bool keepsFolder, Guid? tabIn, double? positioned) {
            List<JsonObject> folders = [GroupOf(group)];
            if (keepsFolder) folders.Insert(0, FolderOf(folder, "Plain", location: "current"));
            return SessionOf(SpaceOf(space, Fixed(1_398), "Trip", "airplane", folders: folders, tabs: [
                TabOf(Fixed(1_397), "Pinned", "https://example.com/pinned", placement: "pinned", activated: 500),
                TabOf(tab, "Moved", "https://example.com/moved", folder: tabIn, activated: 500, positioned: positioned),
                TabOf(other, "Kept", "https://example.com/kept", folder: group, activated: 500)
            ]));
        }
        var start = Session(keepsFolder: true, tabIn: folder, positioned: 600);
        var merged = CloudHolding(start, 1_435);
        var (deleting, moving) = (merged(1_436), merged(1_437));
        deleting.Stage(Session(keepsFolder: false, tabIn: null, positioned: 650), at: 650);
        moving.Stage(Session(keepsFolder: true, tabIn: group, positioned: 700), at: 700);
        using var device = new SyncingDevice(start, merged(1_438));

        device.Merge(Pending(deleting).Where(record => RecordName(record["id"]!) == Name(SyncRecordKind.Folder, folder)));
        var repaired = device.Journal.Value(SyncRecordKind.Tab, tab)!;
        Assert.Null(repaired["folderID"]);
        Assert.Equal(At(600) + 0.001, repaired["positionModifiedAt"]!.GetValue<double>(), precision: 6);

        var arrived = SpaceIn(device.Merge(Pending(moving).Where(record => RecordName(record["id"]!) == Name(SyncRecordKind.Tab, tab))), space)!;
        Assert.Contains(arrived["tabs"]!.AsArray(),
            item => StoredSessionCodec.Identity(item!["id"]) == tab && StoredSessionCodec.Identity(item["folderID"]) == group);
    }
}
