using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;

namespace CrestCore.Tests;

public sealed class ArchiveRecoveryTests {
    #region Actions - Archive recovery

    /// The earlier close stays closed. A single restore shrinks the group,
    /// invalidates the menu that offered all three, and leaves the rest
    /// recoverable together after launch, even across a repeated delivery.
    [Fact]
    public void RestoreOneIncomingClosureAfterRelaunch() {
        var (space, shown, earlier) = (Fixed(1_800), Fixed(1_801), Fixed(1_802));
        Guid[] tabs = [Fixed(1_805), Fixed(1_803), Fixed(1_804)];
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(24), [shown, earlier, .. tabs]);
        var cloud = CloudHolding(session, 1_810);
        using var source = new SyncingDevice(session, cloud(1_811));
        using var receiver = new SyncingDevice(session, cloud(1_812));
        var window = source.Open(space, shown);
        source.Edit(workspace => new CloseTab(workspace, window, space, earlier));
        Settle(source, receiver);
        source.Edit(workspace => new ClearCurrentTabs(workspace, window, space, Fixed(1_813), KeptTabId: shown));
        var records = Pending(source.Journal).ToArray();
        source.MarkUploaded();
        receiver.Merge(records);
        Assert.All(ArchiveRows(source.Session, space), row => Assert.Null(row.RestoreGroup));
        var rows = ArchiveRows(receiver.StoredSession, space);
        Assert.Null(rows.Single(row => row.Id == earlier).RestoreGroup);
        var group = Assert.IsType<SyncedTabRestore>(rows.Single(row => row.Id == tabs[0]).RestoreGroup);
        Assert.Equal(tabs.Length, group.Count);
        Assert.DoesNotContain("syncEventID", receiver.StoredJournal.ToJsonString(), StringComparison.Ordinal);

        using var returning = new SyncingDevice(receiver.StoredSession, receiver.Journal);
        var here = returning.Open(space, shown);
        returning.Merge(records);
        returning.Edit(workspace => new RestoreArchivedTab(workspace, here, space, tabs[2]));
        var refused = Assert.Throws<Rejected>(() => returning.Send(workspace => new RestoreSyncedTabs(workspace, here, space, group)));
        Assert.IsType<SelectionChanged>(refused.Rejection);
        var remaining = Assert.IsType<SyncedTabRestore>(ArchiveRows(returning.Session, space).Single(row => row.Id == tabs[0]).RestoreGroup);
        Assert.Equal(group with { Count = 2 }, remaining);
        returning.Edit(workspace => new RestoreSyncedTabs(workspace, here, space, remaining));
        Assert.Equal([.. tabs, shown], Ids(SpaceIn(returning.StoredSession, space)!["tabs"]));
        Settle(returning, source);
        returning.Merge(records);
        foreach (var device in new[] { returning, source }) {
            AssertOpen(device, space, tabs);
            AssertArchived(device, space, earlier);
        }
    }

    /// Same timestamp and writer, but separate arrivals in the same Space.
    /// A deletion, a tab never open here and a different Space in the very
    /// same delivery must not join either group.
    [Fact]
    public void OnlyOpenTabsClosedByTheSameMergeInOneSpaceRestoreTogether() {
        var (space, other, away) = (Fixed(1_820), Fixed(1_821), Fixed(1_822));
        var (first, second, third, fourth, deleted, unseen, elsewhere) =
            (Fixed(1_823), Fixed(1_824), Fixed(1_825), Fixed(1_826), Fixed(1_827), Fixed(1_828), Fixed(1_829));
        var activated = HoursAgo(1);
        var closed = HoursAgo(0);
        var session = SessionOf(SpaceOf(space, Fixed(1_830), tabs: new[] { first, second, third, fourth, deleted }
            .Select(id => TabOf(id, activated: activated))), SpaceOf(other, Fixed(1_831), tabs: [TabOf(elsewhere, activated: activated)]));
        using var device = new SyncingDevice(session, CloudHolding(session, 1_832)(1_833));
        JsonObject Close(Guid tab, Guid owner) => SavedRecord(SyncRecordKind.Archive,
            ArchivedOf(TabValue(TabOf(tab, activated: activated), owner), closed), 1_000, away);

        device.Merge(Close(first, space), Close(second, space));
        device.Merge(Close(third, space), Close(fourth, space), Close(unseen, space), Close(elsewhere, other),
            Close(deleted, space), TombstoneRecord(SyncRecordKind.Tab, deleted, space, 1_001, away, SyncDeletionReason.ExplicitDelete, closed));
        var rows = ArchiveRows(device.Session, space).ToDictionary(row => row.Id, row => row.RestoreGroup);
        Assert.NotEqual(rows[first]!.EventId, rows[third]!.EventId);
        Assert.Equal(2, rows[first]!.Count);
        Assert.Equal(2, rows[third]!.Count);
        Assert.Null(rows[deleted]);
        Assert.Null(rows[unseen]);
        Assert.Null(Assert.Single(ArchiveRows(device.Session, other)).RestoreGroup);
    }

    private static ArchiveUtilityRow[] ArchiveRows(JsonObject session, Guid space) =>
        [.. UtilityEntry.FromArchive(StoredSessionCodec.DecodeSpace(SpaceIn(session, space))).Select(entry => (ArchiveUtilityRow)entry.Row)];

    #endregion
}
