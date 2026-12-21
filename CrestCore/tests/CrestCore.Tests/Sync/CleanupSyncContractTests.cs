using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

namespace CrestCore.Tests;

/// How current-tab cleanup travels: a device that was away cleans up from an
/// old copy before it hears from the cloud, and what it archived must never
/// close a tab its Space still keeps on another device.
public sealed partial class BrowserContractsTests {
    #region Actions - Cleanup

    /// A device that was away sweeps at launch, before it hears that another
    /// device used the tab an hour ago. The tab stays open on both, whichever
    /// device's clock is ahead, and neither keeps an archived copy.
    [Theory]
    [InlineData(0)]
    [InlineData(100)]
    public void AStaleDevicesCleanupLeavesATabAnotherDeviceUsedSince(int clockAhead) {
        var (space, used) = (Fixed(1_500), Fixed(1_501));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), used);
        var cloud = CloudHolding(stale, 1_590);
        using var inUse = new SyncingDevice(CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(1), used), cloud(1_591));
        using var away = new SyncingDevice(stale, ClockAhead(cloud(1_592), by: clockAhead));

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        Assert.Contains(used, ArchivedIds(SpaceIn(away.Session, space)!["archivedTabs"]));
        Settle(inUse, away);

        foreach (var device in new[] { inUse, away }) AssertOpen(device, space, used);
    }

    /// The person chose to never archive tabs while a device was away under
    /// the twelve hours every Space starts with. That device sweeps every tab
    /// it knows before it hears of the choice, though nobody used them since,
    /// and its archives and deletions reach the others in separate batches,
    /// in either order. Every tab stays open, and the device that was away
    /// opens them again.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ACleanupUnderASettingTheSpaceLeftKeepsEveryTabOpen(bool archivesFirst) {
        var space = Fixed(1_510);
        Guid[] tabs = [.. Enumerable.Range(1_511, 12).Select(Fixed)];
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), tabs);
        var cloud = CloudHolding(stale, 1_593);
        using var inUse = new SyncingDevice(stale, cloud(1_594));
        using var away = new SyncingDevice(stale, ClockAhead(cloud(1_595), by: 100));
        inUse.Edit(workspace => new SetBrowsingPreferences(workspace, space, CurrentTabCleanup.Never, ContentBlockingPolicy.Balanced,
            StoredSessionCodec.DefaultBrowsingPreferences.DataRetention));

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        var swept = Pending(away.Journal).ToLookup(record => record["tombstone"] is null);
        away.MarkUploaded();
        Assert.Equal(tabs.Length, swept[false].Count());
        foreach (var batch in archivesFirst ? new[] { true, false } : [false, true]) {
            inUse.Merge(swept[batch]);
            AssertOpen(inUse, space, tabs);
        }
        Settle(inUse, away);

        foreach (var device in new[] { inUse, away }) AssertOpen(device, space, tabs);
    }

    /// An away device can send the same archive again at a higher clock
    /// after the person has already restored the tab. Only a new close,
    /// or a deliberate deletion, should put it back in the archive.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ARepeatedArchiveCannotCloseATabRestoredSince(bool knewTab) {
        var (space, tab, away, shown) = (Fixed(1_717), Fixed(1_718), Fixed(1_719), Fixed(1_722));
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(24), knewTab ? [shown, tab] : [shown]);
        using var device = new SyncingDevice(session, CloudHolding(session, 1_720)(1_721));
        var window = device.Open(space, shown);
        var closed = HoursAgo(2);
        var archived = ArchivedOf(TabValue(TabOf(tab, activated: HoursAgo(24)), space), closed);
        var entry = SavedRecord(SyncRecordKind.Archive, archived, 1_000, away);
        if (knewTab) device.Merge(entry, TombstoneRecord(SyncRecordKind.Tab, tab, space, 1_001, away, SyncDeletionReason.Superseded, closed));
        else device.Merge(entry);
        AssertArchived(device, space, tab);
        device.Edit(workspace => new RestoreArchivedTab(workspace, window, space, tab));
        device.MarkUploaded();

        using var returning = new SyncingDevice(device.Session, device.Journal);
        var replay = SavedRecord(SyncRecordKind.Archive, archived.DeepClone().AsObject(), 2_000, away);
        returning.Merge(replay);
        AssertOpen(returning, space, tab);
        Assert.Contains(Name(SyncRecordKind.Archive, tab), returning.Journal.Pending);
        returning.MarkUploaded();
        returning.Merge(replay);
        Assert.Empty(returning.Journal.Pending);
        returning.Merge(TombstoneRecord(SyncRecordKind.Tab, tab, space, 2_001, away, SyncDeletionReason.Superseded, closed));
        AssertOpen(returning, space, tab);

        var later = HoursAgo(-1);
        returning.Merge(SavedRecord(SyncRecordKind.Archive, ArchivedOf(TabValue(TabOf(tab), space), later), 3_000, away),
            TombstoneRecord(SyncRecordKind.Tab, tab, space, 3_001, away, SyncDeletionReason.Superseded, later));
        AssertArchived(returning, space, tab);
    }

    /// A tab nobody used for as long as its Space asks is archived on every
    /// device by the first that sweeps it, whatever the others last did with it.
    [Fact]
    public void ACleanupArchivesATabNobodyUsedForTheSpacesLifetimeEverywhere() {
        var (space, idle) = (Fixed(1_530), Fixed(1_531));
        var known = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), idle);
        var cloud = CloudHolding(known, 1_596);
        using var other = new SyncingDevice(CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(13), idle), cloud(1_597));
        using var sweeping = new SyncingDevice(known, cloud(1_598));

        sweeping.Edit(workspace => new SweepExpiredRecords(workspace));
        Settle(other, sweeping);

        foreach (var device in new[] { other, sweeping }) {
            var held = SpaceIn(device.Session, space)!;
            Assert.DoesNotContain(idle, Ids(held["tabs"]));
            Assert.Contains(idle, ArchivedIds(held["archivedTabs"]));
        }
    }

    /// A device that takes a cleanup's archive before the deletion that comes
    /// with it passes the deletion on as a cleanup's, not as a close, so a third
    /// device still weighs it by when the tab was used there.
    [Fact]
    public void ACleanupStaysACleanupOnTheDevicesItReaches() {
        var (space, idle) = (Fixed(1_535), Fixed(1_536));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), idle);
        var cloud = CloudHolding(session, 1_605);
        using var receiving = new SyncingDevice(session, cloud(1_606));
        using var sweeping = new SyncingDevice(session, cloud(1_607));

        sweeping.Edit(workspace => new SweepExpiredRecords(workspace));
        receiving.Merge(sweeping.Journal.Record(SyncRecordKind.Archive, idle)!);

        Assert.Equal(SyncDeletionReason.Retention.Name,
            receiving.Journal.Record(SyncRecordKind.Tab, idle)!["tombstone"]!["reason"]!.GetValue<string>());
    }

    /// A device that kept a tab from a stale cleanup took its archive record
    /// back. The cleanup's deletion of the tab still arrives there later, from
    /// a build that passes it on as a close, or dated by a merge long after the
    /// cleanup, and at a later version. The tab stays open and is written past
    /// the deletion: closing it would leave it in neither the sidebar nor the
    /// archive. A close the person makes afterwards still closes it.
    [Theory]
    [InlineData("superseded")]
    [InlineData("retention")]
    public void ATabKeptFromACleanupOutlivesItsLateDeletionUntilThePersonClosesIt(string reason) {
        var (space, kept, away) = (Fixed(1_537), Fixed(1_538), Fixed(1_608));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(13), kept);
        using var inUse = new SyncingDevice(session, CloudHolding(session, 1_609)(1_610));
        var tab = TabValue(TabOf(kept, activated: HoursAgo(24 * 5)), space);
        JsonObject Archived(double at, string why, ulong clock) => SavedRecord(SyncRecordKind.Archive,
            new JsonObject { ["tab"] = tab.DeepClone(), ["archivedAt"] = At(at), ["reason"] = why }, clock, away);

        inUse.Merge(Archived(HoursAgo(3), "autoCleanup", 1_000));
        AssertOpen(inUse, space, kept);
        inUse.Merge(TombstoneRecord(SyncRecordKind.Tab, kept, space, 2_000, away, SyncDeletionReason.Named(reason)!, HoursAgo(0)));
        AssertOpen(inUse, space, kept);
        Assert.Contains(Name(SyncRecordKind.Tab, kept), inUse.Journal.Pending);
        Assert.True(SyncVersionOf(inUse.Journal.Version(Name(SyncRecordKind.Tab, kept))).Clock > 2_000);

        inUse.Merge(TombstoneRecord(SyncRecordKind.Tab, kept, space, 3_001, away, SyncDeletionReason.Superseded, HoursAgo(0)),
            Archived(HoursAgo(0), "closed", 3_000));
        var held = SpaceIn(inUse.Session, space)!;
        Assert.DoesNotContain(kept, Ids(held["tabs"]));
        Assert.Contains(kept, ArchivedIds(held["archivedTabs"]));
    }

    /// Closing a tab is the person's word, not cleanup's: it closes on every
    /// device though another used it an hour ago and the Space never archives.
    [Fact]
    public void ATabThePersonClosedClosesEverywhereHoweverRecentlyItWasUsed() {
        var (space, closed) = (Fixed(1_540), Fixed(1_541));
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(1), closed);
        var cloud = CloudHolding(session, 1_599);
        using var other = new SyncingDevice(session, cloud(1_600));
        using var closing = new SyncingDevice(session, cloud(1_601));

        closing.Edit(workspace => new CloseTab(workspace, closing.Open(space, closed), space, closed));
        Settle(other, closing);

        foreach (var device in new[] { other, closing }) {
            var held = SpaceIn(device.Session, space)!;
            Assert.DoesNotContain(closed, Ids(held["tabs"]));
            Assert.Contains(closed, ArchivedIds(held["archivedTabs"]));
        }
    }

    /// The person closed a tab on one device that another had cleaned up. The
    /// one that cleaned it up passes the close on as a close, not as its own
    /// cleanup, so a third that used the tab meanwhile closes it too.
    [Fact]
    public void ACloseStaysACloseOnADeviceThatCleanedTheTabUp() {
        var (space, closed, closing) = (Fixed(1_571), Fixed(1_572), Fixed(1_636));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(13), closed);
        using var away = new SyncingDevice(session, CloudHolding(session, 1_637)(1_638));

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        away.MarkUploaded();
        var archived = new JsonObject {
            ["tab"] = TabValue(TabOf(closed, activated: HoursAgo(1)), space),
            ["archivedAt"] = At(HoursAgo(0)),
            ["reason"] = "closed"
        };
        away.Merge(SavedRecord(SyncRecordKind.Archive, archived, 2_000, closing),
            TombstoneRecord(SyncRecordKind.Tab, closed, space, 2_001, closing, SyncDeletionReason.Superseded, HoursAgo(0)));

        Assert.Equal("closed", away.Journal.Record(SyncRecordKind.Archive, closed)!["payload"]!["value"]!["reason"]!.GetValue<string>());
    }

    /// Cleanup only ever takes open tabs, so one another device pinned before
    /// hearing of the sweep stays pinned, however long nobody used it.
    [Fact]
    public void AStaleDevicesCleanupLeavesATabAnotherDevicePinned() {
        var (space, pinned) = (Fixed(1_550), Fixed(1_551));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), pinned);
        var cloud = CloudHolding(session, 1_602);
        using var pinning = new SyncingDevice(session, cloud(1_603));
        using var away = new SyncingDevice(session, ClockAhead(cloud(1_604), by: 100));

        pinning.Edit(workspace => new MoveTab(workspace, space, pinned, TabPlacement.Pinned, null, null, LeavesSplit: false));
        away.Edit(workspace => new SweepExpiredRecords(workspace));
        Settle(pinning, away);

        foreach (var device in new[] { pinning, away }) {
            AssertOpen(device, space, pinned);
            Assert.Equal("pinned", SpaceIn(device.Session, space)!["tabs"]!.AsArray()
                .Single(tab => StoredSessionCodec.Identity(tab!["id"]) == pinned)!["placement"]!.GetValue<string>());
        }
    }

    /// A tab pinned or saved long before a device that was away swept it as an
    /// open tab stays where it was put, however its archive record and its
    /// deletion arrive, though nobody used it since.
    [Theory]
    [MemberData(nameof(CleanupArrivals))]
    public void ACleanupLeavesATabPinnedOrSavedLongBeforeIt(string arrival, string reason) {
        foreach (string placement in new[] { "pinned", "saved" }) {
            var (space, put, away) = (Fixed(1_555), Fixed(1_556), Fixed(1_611));
            var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), put);
            var held = FirstSpace(session)["tabs"]![0]!.AsObject();
            (held["placement"], held["positionModifiedAt"]) = (placement, At(HoursAgo(48)));
            using var device = new SyncingDevice(session, CloudHolding(session, 1_612)(1_613));

            MergeCleanup(device, TabValue(TabOf(put, activated: HoursAgo(24 * 5)), space), HoursAgo(1), away, arrival, reason);

            AssertOpen(device, space, put);
            Assert.Equal(placement, SpaceIn(device.Session, space)!["tabs"]!.AsArray()
                .Single(tab => StoredSessionCodec.Identity(tab!["id"]) == put)!["placement"]!.GetValue<string>());
        }
    }

    /// A device that still had a pinned tab in its open tabs swept it, and
    /// another took the archived copy back before this one heard of either. The
    /// tab stays pinned here, since it would be in neither place otherwise.
    [Fact]
    public void ACleanupLeavesAPinnedTabWhoseArchivedCopyIsGone() {
        var (space, pinned, away) = (Fixed(1_567), Fixed(1_568), Fixed(1_629));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), pinned);
        var held = FirstSpace(session)["tabs"]![0]!.AsObject();
        (held["placement"], held["positionModifiedAt"]) = ("pinned", At(HoursAgo(48)));
        using var device = new SyncingDevice(session, CloudHolding(session, 1_630)(1_631));

        device.Merge(TombstoneRecord(SyncRecordKind.Tab, pinned, space, 2_000, away, SyncDeletionReason.Retention, HoursAgo(1)),
            TombstoneRecord(SyncRecordKind.Archive, pinned, space, 2_001, Fixed(1_632), SyncDeletionReason.Superseded, HoursAgo(0)));

        AssertOpen(device, space, pinned);
    }

    /// The person unpinned a tab and cleanup archived it from the open tabs.
    /// A device that was away and still shows it pinned archives it too.
    [Theory]
    [MemberData(nameof(CleanupArrivals))]
    public void ACleanupArchivesATabUnpinnedBeforeItWhereItIsStillPinned(string arrival, string reason) {
        var (space, unpinned, away) = (Fixed(1_557), Fixed(1_558), Fixed(1_614));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), unpinned);
        var held = FirstSpace(session)["tabs"]![0]!.AsObject();
        (held["placement"], held["positionModifiedAt"]) = ("pinned", At(HoursAgo(48)));
        using var device = new SyncingDevice(session, CloudHolding(session, 1_615)(1_616));

        MergeCleanup(device, TabValue(TabOf(unpinned, activated: HoursAgo(24 * 5), positioned: HoursAgo(2)), space), HoursAgo(1), away, arrival,
            reason);

        AssertArchived(device, space, unpinned);
    }

    /// A cleanup the Space would not have made leaves its tab open however its
    /// archive record and its deletion arrive, also from a build that passes a
    /// cleanup it received on as a close.
    [Theory]
    [MemberData(nameof(CleanupArrivals))]
    public void AStaleCleanupLeavesATabInWhateverOrderItArrives(string arrival, string reason) {
        var (space, used, away) = (Fixed(1_559), Fixed(1_560), Fixed(1_617));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(1), used);
        using var device = new SyncingDevice(session, CloudHolding(session, 1_618)(1_619));

        MergeCleanup(device, TabValue(TabOf(used, activated: HoursAgo(24 * 5)), space), HoursAgo(0), away, arrival, reason);

        AssertOpen(device, space, used);
        Assert.Contains(Name(SyncRecordKind.Tab, used), device.Journal.Pending);
    }

    /// A third device accepts a cleanup before it hears of the choice that
    /// should have kept the tab. Neither of the other devices is online to
    /// correct the cleanup, and the cloud can repeat the records on relaunch.
    [Theory]
    [MemberData(nameof(CleanupArrivals))]
    public void AReceivedCleanupIsTakenBackWhenTheSpaceArrivesLast(string arrival, string reason) {
        var (space, idle, away) = (Fixed(1_710), Fixed(1_711), Fixed(1_712));
        var (closed, deleted) = (Fixed(1_715), Fixed(1_716));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), idle, closed, deleted);
        using var device = new SyncingDevice(stale, CloudHolding(stale, 1_713)(1_714));
        var chosen = ChosenSpace(device, space, CurrentTabCleanup.Never, HoursAgo(24), 3_000);
        var tab = TabValue(TabOf(idle, activated: HoursAgo(24 * 5)), space);
        var swept = HoursAgo(1);

        MergeCleanup(device, tab, swept, away, arrival, reason);
        device.Merge(SavedRecord(SyncRecordKind.Archive, ArchivedOf(TabValue(TabOf(closed), space), swept), 2_001, away),
            TombstoneRecord(SyncRecordKind.Tab, closed, space, 2_002, away, SyncDeletionReason.Superseded, swept),
            TombstoneRecord(SyncRecordKind.Tab, deleted, space, 2_003, away, SyncDeletionReason.ExplicitDelete, swept));
        AssertArchived(device, space, idle);
        device.MarkUploaded();
        using var returning = new SyncingDevice(device.Session, device.Journal);
        MergeCleanup(returning, tab.DeepClone().AsObject(), swept, away, "together", reason);
        returning.Merge(chosen);

        AssertOpen(returning, space, idle);
        AssertArchived(returning, space, closed);
        AssertArchived(returning, space, deleted);
        Assert.Contains(Name(SyncRecordKind.Tab, idle), returning.Journal.Pending);
    }

    /// The person closed on another device a tab this one had taken back out of
    /// the archive. It closes here too, also when its deletion arrives first.
    [Fact]
    public void ATabTakenBackFromTheArchiveClosesWhenAnotherDeviceClosesIt() {
        var (space, closed, other) = (Fixed(1_561), Fixed(1_562), Fixed(1_620));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(1), closed);
        using var device = new SyncingDevice(session, CloudHolding(session, 1_621)(1_622));
        var tab = TabValue(TabOf(closed, activated: HoursAgo(24 * 5)), space);
        JsonObject Archived(double at, string why, ulong clock) => SavedRecord(SyncRecordKind.Archive,
            new JsonObject { ["tab"] = tab.DeepClone(), ["archivedAt"] = At(at), ["reason"] = why }, clock, other);

        device.Merge(Archived(HoursAgo(0.5), "autoCleanup", 1_000));
        AssertOpen(device, space, closed);
        device.MarkUploaded();
        device.Merge(TombstoneRecord(SyncRecordKind.Tab, closed, space, 2_001, other, SyncDeletionReason.Superseded, HoursAgo(0)));
        device.Merge(Archived(HoursAgo(0), "closed", 2_000));

        AssertArchived(device, space, closed);
    }

    /// The person closed on one device a tab another had taken back out of the
    /// archive, while it showed a page that never syncs, such as a file. No
    /// archive record says so. The tab still closes on both, and both stop
    /// writing, whether the person took it back or this device did for a
    /// cleanup its Space would not have made.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ATabClosedOnAPageThatNeverSyncsClosesWhereItWasTakenBack(bool restored) {
        var (space, closed) = (Fixed(1_567), Fixed(1_568));
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(1), closed);
        var cloud = CloudHolding(session, 1_629);
        using var device = new SyncingDevice(session, cloud(1_630));
        using var known = new SyncingDevice(session, cloud(1_633));
        if (restored) {
            device.Edit(workspace => new CloseTab(workspace, device.Open(space, closed), space, closed));
            Settle(device, known);
            device.Edit(workspace => new RestoreArchivedTab(workspace, device.Open(space, closed), space, closed));
        } else device.Merge(SavedRecord(SyncRecordKind.Archive, new JsonObject {
            ["tab"] = TabValue(TabOf(closed, activated: HoursAgo(24 * 5)), space),
            ["archivedAt"] = At(HoursAgo(0)),
            ["reason"] = "autoCleanup"
        }, 1_000, Fixed(1_634)));
        Settle(device, known);
        var elsewhere = known.Session;
        FirstSpace(elsewhere)["tabs"]!.AsArray().Single(tab => StoredSessionCodec.Identity(tab!["id"]) == closed)!["url"] = "file:///notes.pdf";
        using var other = new SyncingDevice(elsewhere, known.Journal);

        other.Edit(workspace => new CloseTab(workspace, other.Open(space, closed), space, closed));
        for (var sent = 0; sent < SyncTabCleanups.MaximumOutlived; sent++) {
            device.Merge(Pending(other.Journal));
            other.MarkUploaded();
            other.Merge(Pending(device.Journal));
            device.MarkUploaded();
        }
        Settle(device, other);

        foreach (var synced in new[] { device, other }) Assert.DoesNotContain(closed, Ids(SpaceIn(synced.Session, space)!["tabs"]));
    }

    /// A deletion whose archive record never comes keeps the tab's record
    /// beside it for a month and no longer.
    [Fact]
    public void ATabsRecordLeavesItsDeletionOnceItsArchiveRecordIsOverdue() {
        var (space, closed) = (Fixed(1_569), Fixed(1_570));
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(1), closed);
        var journal = CloudHolding(session, 1_635)(1_636);
        FirstSpace(session)["tabs"] = new JsonArray();
        var (arrived, month) = (HoursAgo(0), NativeSyncJournal.KeepsBeforeDeletion.TotalSeconds);

        journal.Merge([TombstoneRecord(SyncRecordKind.Tab, closed, space, 1_000, Fixed(1_637), SyncDeletionReason.Superseded, arrived)], arrived);
        foreach (var (later, keeps) in new[] { (month, true), (month + 1, false) }) {
            journal.Stage(session, SyncDeletionReason.Superseded, arrived + later);
            var deletion = journal.Record(SyncRecordKind.Tab, closed)!;
            Assert.NotNull(deletion["tombstone"]);
            Assert.Equal(keeps, deletion.ContainsKey("beforeDeletion"));
        }
        Assert.DoesNotContain(Name(SyncRecordKind.Tab, closed), journal.Pending);
    }

    /// A device that was away renames a Space under the cleanup it left. The
    /// cleanup the person chose meanwhile stays, with the new name, also when
    /// an earlier build that doesn't date the choice made it.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ACleanupTheSpaceChoseOutlivesAStaleDevicesEditOfTheSpace(bool dated) {
        var (space, kept) = (Fixed(1_563), Fixed(1_564));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), kept);
        var chosen = dated ? stale : CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(24 * 5), kept);
        using var inUse = new SyncingDevice(chosen, CloudHolding(chosen, 1_623)(1_624));
        using var away = new SyncingDevice(stale, ClockAhead(CloudHolding(stale, 1_623)(1_625), by: 100));

        if (dated)
            inUse.Edit(workspace => new SetBrowsingPreferences(workspace, space, CurrentTabCleanup.Never, ContentBlockingPolicy.Balanced,
                StoredSessionCodec.DefaultBrowsingPreferences.DataRetention));
        away.Edit(workspace => new SetSpaceIdentity(workspace, space, "Renamed", "sparkles", SpaceAccent.Indigo));
        Settle(inUse, away);

        foreach (var device in new[] { inUse, away }) {
            var held = SpaceIn(device.Session, space)!;
            Assert.Equal("Renamed", held["name"]!.GetValue<string>());
            Assert.Equal(CurrentTabCleanup.Never.Name, held["browsingPreferences"]!["currentTabCleanupPolicy"]!.GetValue<string>());
        }
    }

    /// The person goes back to the cleanup every Space starts with, from one an
    /// earlier build didn't date. Every device takes it.
    [Fact]
    public void GoingBackToTheStartingCleanupReachesADeviceWithAnUndatedChoice() {
        var (space, tab) = (Fixed(1_569), Fixed(1_570));
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(1), tab);
        var cloud = CloudHolding(session, 1_633);
        using var changed = new SyncingDevice(session, cloud(1_634));
        using var other = new SyncingDevice(session, cloud(1_635));

        changed.Edit(workspace => new SetBrowsingPreferences(workspace, space, CurrentTabCleanup.After12Hours, ContentBlockingPolicy.Balanced,
            StoredSessionCodec.DefaultBrowsingPreferences.DataRetention));
        Settle(changed, other);

        foreach (var device in new[] { changed, other })
            Assert.Equal(CurrentTabCleanup.After12Hours.Name,
                SpaceIn(device.Session, space)!["browsingPreferences"]!["currentTabCleanupPolicy"]!.GetValue<string>());
    }

    /// The person chose to never archive tabs and closed that device before
    /// another, still under twelve hours, opened and swept its tabs. Nothing but
    /// the Space reaches the second one, and it opens every tab again by itself,
    /// in its folder, whether or not the cloud already has its sweep. A build
    /// before the choice was dated may have made it.
    [Theory]
    [InlineData(false, true)]
    [InlineData(true, true)]
    [InlineData(false, false)]
    [InlineData(true, false)]
    public void ADeviceTakesItsOwnCleanupBackOnceItHearsTheSpaceKeepsItsTabs(bool sent, bool dated) {
        var (space, folder) = (Fixed(1_640), Fixed(1_641));
        Guid[] tabs = [.. Enumerable.Range(1_642, 4).Select(Fixed)];
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), tabs);
        FirstSpace(stale)["folders"] = new JsonArray(FolderOf(folder, "Trip", location: "current"));
        FirstSpace(stale)["tabs"]![1]!["folderID"] = SwiftId(folder);
        using var away = new SyncingDevice(stale, CloudHolding(stale, 1_650)(1_651));
        var chosen = ChosenSpace(away, space, CurrentTabCleanup.Never, dated ? HoursAgo(24) : null, 1_000);

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        Assert.All(tabs, tab => AssertArchived(away, space, tab));
        if (sent) away.MarkUploaded();
        away.Merge(chosen);

        AssertOpen(away, space, tabs);
        Assert.Equal(folder, StoredSessionCodec.Identity(SpaceIn(away.Session, space)!["tabs"]!.AsArray()
            .Single(tab => StoredSessionCodec.Identity(tab!["id"]) == tabs[1])!["folderID"]));
        Assert.All(tabs, tab => Assert.Contains(Name(SyncRecordKind.Tab, tab), away.Journal.Pending));
        away.Edit(workspace => new SweepExpiredRecords(workspace));
        AssertOpen(away, space, tabs);
    }

    /// Another device used a tab and closed for good before this one swept it
    /// from its old copy. The tab opens again here by itself, on the page the
    /// other left it at, whichever device's clock is ahead.
    [Theory]
    [InlineData(1)]
    [InlineData(1_000)]
    public void ADeviceTakesItsOwnCleanupBackOnceItHearsTheTabWasUsed(ulong clock) {
        var (space, used, other) = (Fixed(1_652), Fixed(1_653), Fixed(1_654));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), used);
        using var away = new SyncingDevice(stale, ClockAhead(CloudHolding(stale, 1_655)(1_656), by: 100));
        var browsed = Browsed(away, used, HoursAgo(1), clock, other);
        away.Edit(workspace => new RenameTab(workspace, space, used, "Trip"));

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        AssertArchived(away, space, used);
        away.Merge(browsed);

        AssertShows(away, space, used, NewerPage);
        Assert.Equal("Trip", away.Journal.Value(SyncRecordKind.Tab, used)!["customTitle"]?.GetValue<string>());
    }

    /// What another device did with a tab before it closed for good reaches this
    /// one apart from the Space, in either order. Once the Space keeps the tabs
    /// this one swept, the tab shows the page the other left it at.
    [Theory]
    [InlineData(true, false, 50)]
    [InlineData(true, false, 1_000)]
    [InlineData(false, false, 50)]
    [InlineData(false, false, 1_000)]
    [InlineData(false, true, 1_000)]
    public void ATabTakenBackKeepsWhatAnotherDeviceDidWithIt(bool tabFirst, bool sent, ulong clock) {
        var (space, used, other) = (Fixed(1_657), Fixed(1_658), Fixed(1_659));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), used);
        using var away = new SyncingDevice(stale, ClockAhead(CloudHolding(stale, 1_660)(1_661), by: 100));
        var chosen = ChosenSpace(away, space, CurrentTabCleanup.Never, HoursAgo(72), 1_001);
        var browsed = Browsed(away, used, HoursAgo(48), clock, other);

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        if (sent) away.MarkUploaded();
        foreach (var record in tabFirst ? new[] { browsed, chosen } : [chosen, browsed]) away.Merge(record);

        AssertShows(away, space, used, NewerPage);
    }

    /// The person closed a tab on another device before this one swept it. It
    /// stays closed when the Space turns out to keep its tabs, in whichever
    /// order the two arrive, and the archive record goes on saying that the
    /// person closed it.
    [Theory]
    [InlineData("Space first", 50)]
    [InlineData("Space first", 1_000)]
    [InlineData("close first", 50)]
    [InlineData("close first", 1_000)]
    [InlineData("together", 50)]
    [InlineData("together", 1_000)]
    [InlineData("one by one", 50)]
    [InlineData("one by one", 1_000)]
    public void ATabThePersonClosedStaysClosedWhenADeviceTakesItsCleanupBack(string arrival, ulong clock) {
        var (space, closed, other) = (Fixed(1_662), Fixed(1_663), Fixed(1_664));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), closed);
        using var away = new SyncingDevice(stale, ClockAhead(CloudHolding(stale, 1_665)(1_666), by: 100));
        var chosen = ChosenSpace(away, space, CurrentTabCleanup.Never, HoursAgo(72), 999);
        JsonObject[] close = [
            SavedRecord(SyncRecordKind.Archive, new JsonObject {
                ["tab"] = TabValue(TabOf(closed, activated: HoursAgo(24 * 5)), space),
                ["archivedAt"] = At(HoursAgo(24)),
                ["reason"] = "closed"
            }, clock, other),
            TombstoneRecord(SyncRecordKind.Tab, closed, space, clock + 1, other, SyncDeletionReason.Superseded, HoursAgo(24))
        ];

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        JsonObject[][] batches = arrival switch {
            "Space first" => [[chosen], close],
            "close first" => [close, [chosen]],
            "one by one" => [[close[0]], [chosen], [close[1]]],
            _ => [[chosen, .. close]]
        };
        foreach (var batch in batches) away.Merge(batch);

        AssertArchived(away, space, closed);
        Assert.Equal("closed", away.Journal.Value(SyncRecordKind.Archive, closed)!["reason"]!.GetValue<string>());
    }

    /// A tab cleaned up before the person chose to keep the Space's tabs stays
    /// archived, whether this device alone cleaned it up or another had done so
    /// first, and also when everything the cloud holds arrives again.
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void ATabCleanedUpBeforeTheSpaceKeptItsTabsStaysArchived(bool elsewhere) {
        var (space, idle, other) = (Fixed(1_667), Fixed(1_668), Fixed(1_669));
        var known = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), idle);
        using var device = new SyncingDevice(known, ClockAhead(CloudHolding(known, 1_670)(1_671), by: 100));
        // Elsewhere the tab went a day before the choice; here the choice comes
        // an hour after the sweep.
        var chosen = ChosenSpace(device, space, CurrentTabCleanup.Never, HoursAgo(elsewhere ? 24 : -1), 2_000);

        device.Edit(workspace => new SweepExpiredRecords(workspace));
        if (elsewhere) device.Merge(TombstoneRecord(SyncRecordKind.Tab, idle, space, 50, other, SyncDeletionReason.Retention, HoursAgo(48)));
        device.MarkUploaded();
        device.Merge(chosen);
        AssertArchived(device, space, idle);
        device.Merge(device.Journal.Records);

        AssertArchived(device, space, idle);
    }

    /// Nothing says when a build that doesn't date the choice made it. Only a
    /// cleanup of the last day counts as made after it.
    [Theory]
    [InlineData(1, true)]
    [InlineData(48, false)]
    public void AnUndatedChoiceTakesBackOnlyARecentCleanup(double hours, bool opens) {
        var (space, swept, at) = (Fixed(1_672), Fixed(1_673), 10_000_000d);
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, at - 24 * 5 * 3_600, swept);
        var journal = CloudHolding(session, 1_674)(1_675);
        var held = FirstSpace(session);
        (held["archivedTabs"], held["tabs"]) = (new JsonArray(ArchivedOf(held["tabs"]![0]!.AsObject(), at, "autoCleanup")), new JsonArray());

        journal.Stage(session, SyncDeletionReason.Retention, at);
        Assert.NotNull(journal.Record(SyncRecordKind.Tab, swept)!["tombstone"]);
        journal.Merge([Edited(journal.Record(SyncRecordKind.Space, space)!, 1_000, Fixed(1_676),
            value => value["browsingPreferences"]!["currentTabCleanupPolicy"] = CurrentTabCleanup.Never.Name)], at + hours * 3_600);

        Assert.Equal(opens, journal.Value(SyncRecordKind.Tab, swept) is not null);
    }

    /// The cloud saves this device's sweep just as the device takes it back. Both
    /// of its records are then written past, so every device opens the tab and
    /// none keeps it in its archive.
    [Fact]
    public void ACleanupTakenBackOnItsWayToTheCloudIsWrittenPast() {
        var (space, swept) = (Fixed(1_684), Fixed(1_685));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), swept);
        using var away = new SyncingDevice(stale, CloudHolding(stale, 1_686)(1_687));
        var chosen = ChosenSpace(away, space, CurrentTabCleanup.Never, HoursAgo(24), 1_000);
        var (tab, archive) = (Name(SyncRecordKind.Tab, swept), Name(SyncRecordKind.Archive, swept));

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        var sent = new[] { tab, archive }.Select(name => (Name: name, Version: away.Journal.Version(name))).ToArray();
        away.Merge(chosen);
        var journal = away.Journal;
        foreach (var (name, version) in sent) journal.MarkUploaded(name, version);

        Assert.NotNull(journal.Value(SyncRecordKind.Tab, swept));
        Assert.NotNull(journal.Record(SyncRecordKind.Archive, swept)!["tombstone"]);
        Assert.All(sent, record => Assert.True(SyncVersionOf(journal.Version(record.Name)).CompareTo(SyncVersionOf(record.Version)) > 0));
        Assert.True(journal.Pending.SetEquals([tab, archive]));
        journal.MarkUploaded();
        Assert.Empty(journal.Pending);
    }

    /// A journal that outgrows what sync keeps gives up the records it keeps
    /// beside deletions before it refuses, so those never stop syncing.
    [Fact]
    public void AJournalThatOutgrowsItsLimitGivesUpWhatItKeepsBesideDeletions() {
        var (space, swept) = (Fixed(1_702), Fixed(1_703));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), swept);
        using var away = new SyncingDevice(stale, CloudHolding(stale, 1_704)(1_705));
        away.Edit(workspace => new SweepExpiredRecords(workspace));
        var (held, size) = (away.Journal, away.Journal.Journal.Read().Length);
        Assert.True(held.Record(SyncRecordKind.Tab, swept)!.ContainsKey("beforeDeletion"));

        Assert.Same(held.Journal, held.Journal.Fitting(size));
        var lean = new JournalUnderTest(held.Journal.Fitting(size - 1));

        Assert.DoesNotContain(lean.Records, record => record.ContainsKey("beforeDeletion") || record.ContainsKey("keptAt"));
        Assert.Equal(held.Records.Select(record => record["version"]!.ToJsonString()), lean.Records.Select(record => record["version"]!.ToJsonString()));
        Assert.True(lean.Pending.SetEquals(held.Pending));
        Assert.Throws<BrowserRuleException>(() => lean.Journal.Fitting(lean.Journal.Read().Length - 1));
    }

    /// The cloud saves an edit just after an older copy of the cloud replaced
    /// everything here. The edit is left to arrive: writing the older copy past
    /// it would undo it on every device.
    [Fact]
    public void AnEditTheCloudSavesAfterAnOlderCopyReplacedItStands() {
        var (space, tab) = (Fixed(1_698), Fixed(1_699));
        var session = CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(1), tab);
        using var device = new SyncingDevice(session, CloudHolding(session, 1_700)(1_701));
        JsonObject[] older = [.. device.Journal.Records.Select(record => record!.DeepClone().AsObject())];
        var name = Name(SyncRecordKind.Tab, tab);

        device.Edit(workspace => new RenameTab(workspace, space, tab, "Renamed"));
        var sent = device.Journal.Version(name);
        device.Replace(older);
        var journal = device.Journal;
        var held = journal.Version(name);
        Assert.True(SyncVersionOf(sent).CompareTo(SyncVersionOf(held)) > 0);
        journal.MarkUploaded(name, sent);

        Assert.Equal(SyncVersionOf(held), SyncVersionOf(journal.Version(name)));
        Assert.Empty(journal.Pending);
    }

    /// Another away device swept the same tab first, so the cloud holds its
    /// archive record when this one takes its own sweep back. That record is
    /// written past as well, or an earlier build would archive the tab from it
    /// again each time it arrived.
    [Theory]
    [InlineData(50)]
    [InlineData(1_000)]
    public void ATabTakenBackLeavesTheArchiveAnotherDevicePutItIn(ulong clock) {
        var (space, swept, other) = (Fixed(1_693), Fixed(1_694), Fixed(1_695));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), swept);
        using var away = new SyncingDevice(stale, ClockAhead(CloudHolding(stale, 1_696)(1_697), by: 100));
        var chosen = ChosenSpace(away, space, CurrentTabCleanup.Never, HoursAgo(24), 1_000);
        var archived = SavedRecord(SyncRecordKind.Archive, new JsonObject {
            ["tab"] = TabValue(TabOf(swept, activated: HoursAgo(24 * 5)), space),
            ["archivedAt"] = At(HoursAgo(2)),
            ["reason"] = "autoCleanup"
        }, clock, other);

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        away.Merge(archived);
        away.Merge(chosen);

        AssertOpen(away, space, swept);
        var archive = Name(SyncRecordKind.Archive, swept);
        Assert.NotNull(away.Journal.Record(SyncRecordKind.Archive, swept)!["tombstone"]);
        Assert.Contains(archive, away.Journal.Pending);
        Assert.True(SyncVersionOf(away.Journal.Version(archive)).Clock > clock);
    }

    /// A device that keeps its archive to itself takes its cleanup back too, and
    /// the tab leaves that archive.
    [Fact]
    public void ADeviceThatDoesNotSyncItsArchiveTakesItsCleanupBack() {
        var (space, swept) = (Fixed(1_688), Fixed(1_689));
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), swept);
        var journal = new JournalUnderTest(Fixed(1_690), historyAndArchive: false);
        journal.Merge(CloudHolding(stale, 1_691)(1_692).Records);
        using var away = new SyncingDevice(stale, journal);
        var chosen = ChosenSpace(away, space, CurrentTabCleanup.Never, HoursAgo(24), 1_000);

        away.Edit(workspace => new SweepExpiredRecords(workspace));
        AssertArchived(away, space, swept);
        away.Merge(chosen);

        AssertOpen(away, space, swept);
        Assert.Empty(ArchivedIds(SpaceIn(away.Session, space)!["archivedTabs"]));
    }

    /// Two devices that were both away swept the same tabs. The one that hears
    /// the other's sweep together with the Space opens them for both.
    [Fact]
    public void TwoAwayDevicesTakeTheirCleanupsBackWithoutTheOneThatChose() {
        var space = Fixed(1_677);
        Guid[] tabs = [.. Enumerable.Range(1_678, 3).Select(Fixed)];
        var stale = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(24 * 5), tabs);
        var cloud = CloudHolding(stale, 1_681);
        using var first = new SyncingDevice(stale, cloud(1_682));
        using var second = new SyncingDevice(stale, cloud(1_683));
        var chosen = ChosenSpace(first, space, CurrentTabCleanup.Never, HoursAgo(24), 1_000);

        first.Edit(workspace => new SweepExpiredRecords(workspace));
        second.Edit(workspace => new SweepExpiredRecords(workspace));
        JsonObject[] sweep = [.. Pending(first.Journal)];
        first.MarkUploaded();
        second.Merge([chosen, .. sweep]);
        AssertOpen(second, space, tabs);
        first.Merge([chosen, .. Pending(second.Journal)]);
        second.MarkUploaded();
        Settle(first, second);

        foreach (var device in new[] { first, second }) AssertOpen(device, space, tabs);
    }

    /// A tab cleaned up everywhere stays closed once its archived copy goes,
    /// whether that ran out of time or the person deleted it.
    [Theory]
    [InlineData("retention")]
    [InlineData("explicitDelete")]
    public void ATabCleanedUpStaysClosedOnceItsArchivedCopyGoes(string reason) {
        var (space, gone, away) = (Fixed(1_565), Fixed(1_566), Fixed(1_626));
        var session = CleanupSession(space, CurrentTabCleanup.After12Hours, HoursAgo(13), gone);
        using var device = new SyncingDevice(session, CloudHolding(session, 1_627)(1_628));

        device.Merge(TombstoneRecord(SyncRecordKind.Tab, gone, space, 2_000, away, SyncDeletionReason.Superseded, HoursAgo(0)),
            TombstoneRecord(SyncRecordKind.Archive, gone, space, 2_001, away, SyncDeletionReason.Named(reason)!, HoursAgo(0)));

        var held = SpaceIn(device.Session, space)!;
        Assert.DoesNotContain(gone, Ids(held["tabs"]));
        Assert.DoesNotContain(gone, ArchivedIds(held["archivedTabs"]));
    }

    #endregion

    #region Actions - Cleanup fixtures

    /// Each way a cleanup's archive record and its deletion reach a device, and
    /// the reason the deletion gives: earlier builds pass a cleanup they
    /// received on as a close.
    public static TheoryData<string, string> CleanupArrivals { get; } = new() {
        { "together", "retention" }, { "together", "superseded" },
        { "archive first", "retention" }, { "archive first", "superseded" },
        { "deletion first", "retention" }, { "deletion first", "superseded" }
    };

    /// Merges the cleanup of `tab`, a tab's value as the device `away` knew it,
    /// archived `at` seconds after 1970, into `device` in the order `arrival`
    /// names, the deletion given for `reason`.
    private static void MergeCleanup(SyncingDevice device, JsonObject tab, double at, Guid away, string arrival, string reason) {
        var (id, space) = (StoredSessionCodec.Identity(tab["id"]), StoredSessionCodec.Identity(tab["spaceID"]));
        var archived = SavedRecord(SyncRecordKind.Archive,
            new JsonObject { ["tab"] = tab, ["archivedAt"] = At(at), ["reason"] = "autoCleanup" }, 1_000, away);
        var deleted = TombstoneRecord(SyncRecordKind.Tab, id, space, 2_000, away, SyncDeletionReason.Named(reason)!, at);
        JsonObject[][] batches = arrival switch {
            "together" => [[archived, deleted]],
            "archive first" => [[archived], [deleted]],
            _ => [[deleted], [archived]]
        };
        foreach (var batch in batches) device.Merge(batch);
    }

    /// The page another device left a tab at.
    private const string NewerPage = "https://example.com/newer";

    /// The record of `space` as a device that has closed since wrote it at
    /// `clock`: the one `device` holds, with `cleanup` chosen `at` seconds after
    /// 1970, or at no date, as earlier builds leave it.
    private static JsonObject ChosenSpace(SyncingDevice device, Guid space, CurrentTabCleanup cleanup, double? at, ulong clock) =>
        Edited(device.Journal.Record(SyncRecordKind.Space, space)!, clock, Fixed(1_639), value => {
            value["browsingPreferences"]!["currentTabCleanupPolicy"] = cleanup.Name;
            if (at is { } chosen) value["currentTabCleanupModifiedAt"] = At(chosen);
        });

    /// The record of `tab` as the device `other` wrote it at `clock`: the one
    /// `device` holds, last shown `at` seconds after 1970 with `NewerPage`.
    private static JsonObject Browsed(SyncingDevice device, Guid tab, double at, ulong clock, Guid other) =>
        Edited(device.Journal.Record(SyncRecordKind.Tab, tab)!, clock, other, value => (value["lastActivatedAt"], value["url"]) = (At(at), NewerPage));

    /// Asserts that `device` holds `tab` open in `space`, showing `page`.
    private static void AssertShows(SyncingDevice device, Guid space, Guid tab, string page) {
        AssertOpen(device, space, tab);
        Assert.Equal(page, SpaceIn(device.Session, space)!["tabs"]!.AsArray()
            .Single(held => StoredSessionCodec.Identity(held!["id"]) == tab)!["url"]!.GetValue<string>());
    }

    private static double HoursAgo(double hours) => DateTimeOffset.UtcNow.AddHours(-hours).ToUnixTimeSeconds();

    /// A session of one Space that archives open tabs as `cleanup` says,
    /// holding `tabs`, last used `activated` seconds after 1970.
    private static JsonObject CleanupSession(Guid space, CurrentTabCleanup cleanup, double activated, params Guid[] tabs) {
        var held = SpaceOf(space, Fixed(1_589), tabs: tabs.Select(tab => TabOf(tab, url: $"https://example.com/{tab:N}", activated: activated)));
        held["browsingPreferences"] = StoredSessionCodec.Encode(
            StoredSessionCodec.DefaultBrowsingPreferences with { CurrentTabCleanup = cleanup });
        return SessionOf(held);
    }

    /// Asserts that `device` holds each of `tabs` open in `space`, and none of
    /// them in its archive.
    private static void AssertOpen(SyncingDevice device, Guid space, params Guid[] tabs) {
        var held = SpaceIn(device.Session, space)!;
        Assert.Empty(tabs.Except(Ids(held["tabs"])));
        Assert.Empty(tabs.Intersect(ArchivedIds(held["archivedTabs"])));
    }

    /// Asserts that `device` holds `tab` in the archive of `space` and not open.
    private static void AssertArchived(SyncingDevice device, Guid space, Guid tab) {
        var held = SpaceIn(device.Session, space)!;
        Assert.DoesNotContain(tab, Ids(held["tabs"]));
        Assert.Contains(tab, ArchivedIds(held["archivedTabs"]));
    }

    #endregion
}
