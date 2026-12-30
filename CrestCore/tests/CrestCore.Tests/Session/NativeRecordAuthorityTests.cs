using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

public sealed class NativeRecordAuthorityTests {
    /// A history entry last visited at `time`, in the stored date format.
    private static JsonObject Visit(double time, string url) => new() {
        ["id"] = Guid.NewGuid().ToString(),
        ["url"] = url,
        ["title"] = "Visit",
        ["firstVisitedAt"] = 0.0,
        ["lastVisitedAt"] = time,
        ["visitCount"] = 2
    };

    private static JsonArray SavedHistory(NativeSessionAuthority core, Guid space) => JsonNode.Parse(core.Checkpoint().Read(space.ToString()))!.AsArray();

    [Fact]
    public void HistoryRemovalMatchesAddressesWithoutTheirFragmentAndClearingKeepsWhatARangeLeavesOut() {
        var f = SavedSession(); var session = f.Document["session"]!; var space = session["spaces"]![0]!;
        space["history"] = new JsonArray([.. new[] { 10.0, 30.0 }.Select(time => (JsonNode)Visit(time, $"https://example.org/{time}"))]);
        using var device = new TestDevice(session);
        var core = device.Authority;

        device.Send(new RemoveHistoryAddress(device.Workspace, f.Space, "https://example.org/30#ignored"));
        var retained = Assert.Single(SavedHistory(core, f.Space));
        Assert.Equal(10.0, retained!["lastVisitedAt"]!.GetValue<double>());

        // Clearing a time range removes the addresses visited within it,
        // then all time removes the rest.
        space["history"] = new JsonArray(Visit(800000000, "https://example.org/recent"), Visit(799990000, "https://example.org/older"));
        using var other = new TestDevice(session);
        var cleared = other.Authority;
        other.Clock.Now = StoredSessionCodec.Date(800000100);
        Assert.IsType<UnknownSpace>(Assert.Throws<Rejected>(() =>
            other.Send(new ClearHistory(other.Workspace, Guid.NewGuid(), BrowsingDataRange.AllTime))).Rejection);
        other.Send(new ClearHistory(other.Workspace, f.Space, BrowsingDataRange.LastHour));
        Assert.Equal("https://example.org/older", Assert.Single(SavedHistory(cleared, f.Space))!["url"]!.GetValue<string>());
        other.Send(new ClearHistory(other.Workspace, f.Space, BrowsingDataRange.AllTime));
        Assert.Empty(SavedHistory(cleared, f.Space));
    }

    [Fact]
    public void ASweepArchivesUnusedTabsAndExpiresRecordsButKeepsWhatWindowsShow() {
        var f = SavedSession(); var session = f.Document["session"]!; var space = session["spaces"]![0]!;
        var current = space["tabs"]![0]!.DeepClone(); var currentId = Guid.NewGuid(); current["id"] = SwiftId(currentId);
        current["placement"] = "current"; current["folderID"] = null; current["splitGroupID"] = null; current["lastActivatedAt"] = 0.0;
        space["tabs"]!.AsArray().Add(current);
        space["browsingPreferences"]!["currentTabCleanupPolicy"] = "after12Hours";
        space["browsingPreferences"]!["dataRetention"] = new JsonObject { ["history"] = "oneDay", ["archive"] = "oneDay" };
        space["history"] = new JsonArray(Visit(0, "https://example.com/old"));
        space["archivedTabs"] = new JsonArray();
        using var device = new TestDevice(session);
        var core = device.Authority;
        var window = device.Showing(session);
        var shown = device.Shown(window);
        device.Clock.Now = StoredSessionCodec.Date(800000100);

        device.Send(new SweepExpiredRecords(device.Workspace));

        var saved = JsonNode.Parse(core.Checkpoint().Read("core"))!["spaces"]![0]!;
        // The tab the window shows survives the sweep, and the window keeps showing it.
        Assert.Single(saved["tabs"]!.AsArray());
        Assert.Equal((shown.ShownSpaceId, shown.ShownTabs), (device.Shown(window).ShownSpaceId, device.Shown(window).ShownTabs),
            new ShownComparer());
        Assert.Equal(currentId, Guid.Parse(Assert.Single(saved["archivedTabs"]!.AsArray())!["tab"]!["id"]!["rawValue"]!.GetValue<string>()));
        Assert.Empty(SavedHistory(core, f.Space));
    }

    /// Another device follows a deletion by its reason, so clearing history
    /// says the person deleted it, and shortening how long a Space keeps its
    /// records says retention did.
    [Fact]
    public void ClearingAndShorteningRetentionLeaveDeletionsThatSayWhy() {
        var (space, visit, archived) = (Fixed(1_740), Fixed(1_741), Fixed(1_742));
        var session = SessionKeepingRecords(space, visit, archived, DataRetention.Forever);

        using var cleared = new SyncingDevice(session, Fixed(1_743));
        cleared.Edit(workspace => new ClearHistory(workspace, space, BrowsingDataRange.AllTime));
        Assert.Equal(SyncDeletionReason.ExplicitDelete.Name, DeletionReason(cleared, SyncRecordKind.History, visit));
        Assert.Null(DeletionReason(cleared, SyncRecordKind.Archive, archived));

        using var shortened = new SyncingDevice(session, Fixed(1_744));
        shortened.Edit(workspace => new SetBrowsingPreferences(workspace, space, CurrentTabCleanup.Never, ContentBlockingPolicy.Balanced,
            new(DataRetention.ThirtyDays, DataRetention.ThirtyDays, DataRetention.Forever)));
        Assert.Empty(Ids(SpaceIn(shortened.Session, space)!["history"]));
        Assert.Empty(ArchivedIds(SpaceIn(shortened.Session, space)!["archivedTabs"]));
        Assert.Equal(SyncDeletionReason.Retention.Name, DeletionReason(shortened, SyncRecordKind.History, visit));
        Assert.Equal(SyncDeletionReason.Retention.Name, DeletionReason(shortened, SyncRecordKind.Archive, archived));
    }

    /// Closing a tab and taking it back each replace one record with the
    /// other, so neither reads as the person deleting the page.
    [Fact]
    public void ClosingAndRestoringATabSupersedeItsRecordsInsteadOfDeletingThem() {
        var (space, shown, tab) = (Fixed(1_745), Fixed(1_746), Fixed(1_747));
        using var device = new SyncingDevice(CleanupSession(space, CurrentTabCleanup.Never, HoursAgo(1), shown, tab), Fixed(1_748));
        var window = device.Open(space, shown);

        device.Edit(workspace => new CloseTab(workspace, window, space, tab));
        Assert.Equal(SyncDeletionReason.Superseded.Name, DeletionReason(device, SyncRecordKind.Tab, tab));
        Assert.NotNull(device.Journal.Value(SyncRecordKind.Archive, tab));

        device.Edit(workspace => new RestoreArchivedTab(workspace, window, space, tab));
        Assert.NotNull(device.Journal.Value(SyncRecordKind.Tab, tab));
        Assert.Equal(SyncDeletionReason.Superseded.Name, DeletionReason(device, SyncRecordKind.Archive, tab));
    }
}
