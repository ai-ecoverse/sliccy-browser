using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

/// Records that arrive in many batches reach the session together, and the
/// transport's saved cursor and server fields never pass one it did not take.
[Collection(nameof(WallClockStorage))]
public sealed class CloudArrivalTests {
    #region Static Variables

    private static readonly DateTimeOffset Start = DateTimeOffset.FromUnixTimeSeconds(1_780_000_000);
    private static readonly Guid CloudDevice = Guid.Parse("C10D0000-0000-4000-8000-000000000001");

    #endregion

    #region Actions - Tests

    [Fact]
    public void AShortDownloadIsTakenWholeOnceItEndsWithItsFieldsAndCursor() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        var clock = new TestClock(Start);
        using var stored = StoredSyncing(directory, fixture.Document, clock: clock);
        stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));
        var tabs = Enumerable.Range(0, 6).Select(_ => Guid.NewGuid()).ToArray();
        var session = stored.Session.Current;

        foreach (var pair in tabs.Chunk(2)) Arrive(stored, fixture.Space, pair);
        stored.App.Send(new SaveCloudEngineState([7]));

        Assert.Same(session, stored.Session.Current);
        Assert.Null(stored.App.Query(new CloudTransport()).EngineState);
        Assert.Empty(Fields(stored.App, tabs));

        var answer = stored.App.Send(new SettleCloudArrivals());

        Assert.Equal(6, Assert.Single(answer.OfType<CloudArrivalsTaken>()).Records);
        Assert.Equal([(byte)7], stored.App.Query(new CloudTransport()).EngineState!);
        Assert.False(stored.App.Query(new CloudTransport()).RequiresFullPull);
        Assert.Equal(6, Fields(stored.App, tabs).Length);
        Assert.Subset(stored.Session.Current.Spaces.Single().Tabs.Select(tab => tab.Id).ToHashSet(), tabs.ToHashSet());
        Assert.Empty(stored.App.Send(new SettleCloudArrivals()).OfType<CloudArrivalsTaken>());
        // With nothing waiting, a cursor is saved at once.
        stored.App.Send(new SaveCloudEngineState([8]));
        Assert.Equal([(byte)8], stored.App.Query(new CloudTransport()).EngineState!);
    }

    [Fact]
    public void ALongDownloadIsTakenAsItGoesOn() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        var clock = new TestClock(Start);
        using var stored = StoredSyncing(directory, fixture.Document, clock: clock);
        stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));

        Assert.Empty(Arrive(stored, fixture.Space, Guid.NewGuid()).OfType<CloudArrivalsTaken>());
        clock.Advance(CloudArrivals.LeastWait);
        Assert.Equal(2, Assert.Single(Arrive(stored, fixture.Space, Guid.NewGuid()).OfType<CloudArrivalsTaken>()).Records);
        Assert.Empty(Arrive(stored, fixture.Space, Guid.NewGuid()).OfType<CloudArrivalsTaken>());
    }

    [Fact]
    public void ALaunchThatEndsWithRecordsWaitingFetchesThemAgain() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        var tab = Guid.NewGuid();
        using (var stored = StoredSyncing(directory, fixture.Document)) {
            stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));
            stored.App.Send(new SaveCloudEngineState([1]));
            Arrive(stored, fixture.Space, tab);
            stored.App.Send(new SaveCloudEngineState([2]));
        }

        using var relaunched = new CrestApp(new AppConfiguration(directory.Path, DevicePlatform.Desktop));
        var kept = relaunched.Query(new CloudTransport());
        Assert.Equal([(byte)1], kept.EngineState!);
        Assert.False(kept.RequiresFullPull);
        Assert.Empty(Fields(relaunched, tab));
    }

    [Fact]
    public void ARecordThatArrivesAgainReplacesTheCopyThatWaitsAndANewerFieldStands() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));
        var (tab, other) = (Guid.NewGuid(), Guid.NewGuid());

        Arrive(stored, fixture.Space, tab, other);
        stored.App.Send(new TakeCloudArrivals([Tab(tab, fixture.Space, 6, "Newest")], [new(Name(tab), [6], 1)]));
        stored.App.Send(new RecordCloudFields([], [Name(other)]));
        stored.App.Send(new SettleCloudArrivals());

        Assert.Equal("Newest", stored.Session.Current.Spaces.Single().Tabs.Single(held => held.Id == tab).Title);
        Assert.Equal([(byte)6], Assert.Single(Fields(stored.App, tab, other)).Fields);
    }

    [Fact]
    public void AMergeThatFailsRequiresAFullPullAndLosesNoCursor() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));
        var tab = Guid.NewGuid();
        Arrive(stored, fixture.Space, tab);
        stored.App.Send(new SaveCloudEngineState([3]));
        RefuseWrites(directory, "journal");

        Assert.IsType<SaveFailed>(Assert.Throws<Rejected>(() => stored.App.Send(new SettleCloudArrivals())).Rejection);

        var kept = stored.App.Query(new CloudTransport());
        Assert.True(kept.RequiresFullPull);
        Assert.Equal([(byte)3], kept.EngineState!);
        Assert.DoesNotContain(stored.Session.Current.Spaces.Single().Tabs, held => held.Id == tab);
    }

    [Fact]
    public void WhatWaitsIsDroppedWhenTheTransportStartsOverOrTheAccountChanges() {
        foreach (CloudTransportIntent ending in new CloudTransportIntent[] {
            new ResetCloudTransport(OverwritesCloud: false), new ObserveCloudAccountChange(CloudAccountTransition.SwitchAccounts)
        }) {
            using var directory = new StorageDirectory();
            var fixture = SavedSession();
            using var stored = StoredSyncing(directory, fixture.Document);
            stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));
            var session = stored.Session.Current;
            var tab = Guid.NewGuid();
            Arrive(stored, fixture.Space, tab);
            stored.App.Send(new SaveCloudEngineState([4]));

            stored.App.Send(ending);

            Assert.Empty(stored.App.Send(new SettleCloudArrivals()).OfType<CloudArrivalsTaken>());
            Assert.Same(session, stored.Session.Current);
            Assert.Null(stored.App.Query(new CloudTransport()).EngineState);
            Assert.Empty(Fields(stored.App, tab));
        }
    }

    [Fact]
    public void WhileThisDevicesCopyOverwritesTheCloudOnlyTheFieldsAreKept() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        stored.App.Send(new OpenCloudTransport(TransportSchema, Legacy: null));
        stored.App.Send(new ResetCloudTransport(OverwritesCloud: true));
        var session = stored.Session.Current;
        var tab = Guid.NewGuid();

        Arrive(stored, fixture.Space, tab);
        stored.App.Send(new SettleCloudArrivals());

        Assert.Same(session, stored.Session.Current);
        Assert.Single(Fields(stored.App, tab));
    }

    #endregion

    #region Actions - Fixtures

    private static IReadOnlyList<Change> Arrive(StoredSync stored, Guid space, params Guid[] tabs) =>
        stored.App.Send(new TakeCloudArrivals([.. tabs.Select(tab => Tab(tab, space, 5, "From the cloud"))],
            [.. tabs.Select(tab => new CloudRecordFields(Name(tab), [5], 1))]));

    private static string Name(Guid tab) => SyncRecordKind.Tab.RecordName(tab);

    private static CloudRecordFields[] Fields(CrestApp app, params Guid[] tabs) => [.. app.Query(new CloudFieldsOf([.. tabs.Select(Name)])).Records];

    private static SyncRecord Tab(Guid id, Guid space, ulong clock, string title) => new(SyncRecordKind.Tab, id, space,
        new SyncVersion(clock, CloudDevice), Schema: 1, Encoding.UTF8.GetBytes(new JsonObject {
            ["type"] = "tab",
            ["value"] = new JsonObject {
                ["id"] = SwiftId(id),
                ["spaceID"] = SwiftId(space),
                ["title"] = title,
                ["url"] = "https://cloud.example/" + id.ToString("N"),
                ["symbol"] = "globe",
                ["placement"] = "current",
                ["lastActivatedAt"] = 800000050.0,
                ["orderToken"] = "8000000000000000"
            }
        }.ToJsonString()), IsTombstone: false);

    #endregion
}
