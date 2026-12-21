using System.Collections.Concurrent;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

namespace CrestCore.Tests;

public sealed partial class BrowserContractsTests {
    /// The time a test sets, which tells each reading the sync worker takes
    /// of it: the worker holds the session gate while it decides whether a
    /// stage is due, and not while it stages.
    private sealed class StagingClock(TestClock time) : IClock {
        #region Variables

        /// For each reading the worker took, whether it was deciding.
        private readonly BlockingCollection<bool> readings = new();

        public DateTimeOffset Now {
            get {
                if (Thread.CurrentThread.Name == "Crest sync staging") readings.Add(Monitor.IsEntered(NativeSessionAuthority.Gate));
                return time.Now;
            }
        }

        #endregion

        #region Actions - Readings

        public IDisposable After(TimeSpan delay, Action elapsed) => time.After(delay, elapsed);

        /// Forgets the readings taken so far.
        public void Forget() {
            while (readings.TryTake(out _)) { }
        }

        /// Whether the worker decides about a stage, passing readings it takes
        /// to stage.
        public bool Decides() {
            while (readings.TryTake(out bool deciding, TimeSpan.FromSeconds(10))) if (deciding) return true;
            return false;
        }

        /// Whether the worker's next reading is to decide, not to stage.
        public bool DecidesNext() => readings.TryTake(out bool deciding, TimeSpan.FromSeconds(10)) && deciding;

        #endregion
    }

    /// A persistent session that syncs, after its launch stage.
    private static (NativeSessionAuthority Session, NativeSyncAuthority Sync) Syncing(JsonNode session) {
        var owner = TestWorkspaces.Session(session);
        return (owner, Syncing(owner));
    }

    /// A sync component `owner` stages into, with the launch stage run.
    private static NativeSyncAuthority Syncing(NativeSessionAuthority owner) {
        var sync = new NativeSyncAuthority(NativeSyncJournal.Fresh(Guid.NewGuid()));
        owner.AttachSync(sync);
        sync.Flush();
        return sync;
    }

    /// Renames `tab` in the session's first Space through the session's own
    /// handler, where a device routes the intent.
    private static void Rename(NativeSessionAuthority owner, JsonNode session, Guid tab, string title) =>
        owner.Handle(new RenameTab(Guid.Empty, SpaceId(session["spaces"]![0]!), tab, title), DateTimeOffset.UtcNow, new TestIds());

    [Fact]
    public void ARecordAnEarlierEditOfABurstRemovedIsDeletedForThatEditsReason() {
        var fixture = SavedSession(); var session = fixture.Document["session"]!.AsObject();
        session.Remove("disposableSeedMarker");
        using var device = new TestDevice(session);
        var (owner, sync) = (device.Authority, Syncing(device.Authority));
        var folder = Guid.NewGuid();
        device.Send(new CreateFolder(device.Workspace, fixture.Space, folder, TabPlacement.Saved, null, "Doomed",
            FolderState.DefaultColor, "folder", [], LeavesSplits: false));
        sync.Flush();
        JsonNode FolderRecord() => JsonNode.Parse(sync.Snapshot.Read())!["records"]!.AsArray().Single(record =>
            record!["id"]!["kind"]!.GetValue<string>() == "folder" && Guid.Parse(record["id"]!["value"]!.GetValue<string>()) == folder)!;
        Assert.NotNull(FolderRecord()["payload"]);

        // The rename is the newest edit, but it did not remove the folder.
        device.Send(new DeleteFolder(device.Workspace, fixture.Space, folder));
        Rename(owner, session, fixture.Tab, "Renamed after the deletion");
        sync.Flush();

        Assert.Equal("explicitDelete", FolderRecord()["tombstone"]!["reason"]!.GetValue<string>());
    }

    [Fact]
    public void APageReportQueuedWhileALongStageIsSavedWaitsItsOwnTime() {
        var fixture = SavedSession(); var session = fixture.Document["session"]!.AsObject();
        session.Remove("disposableSeedMarker");
        var time = new TestClock(DateTimeOffset.UtcNow); var clock = new StagingClock(time);
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Desktop), time, new TestIds());
        var owner = app.Workspace(TestWorkspaces.Open(app, session));
        var sync = new NativeSyncAuthority(NativeSyncJournal.Fresh(Guid.NewGuid()), clock);
        owner.AttachSync(sync);
        sync.Flush();
        var state = owner.Current;
        app.Drain();
        clock.Forget();
        bool Staged() => app.Drain().OfType<SyncJournalChanged>().Any();
        void Report() {
            sync.Queue(state, state, SyncStaging.PageReport);
            app.EndTurn();
        }

        // A report that replaces a stage before it seals takes over how long that one waited, five minutes here.
        Report();
        Assert.True(clock.Decides());
        var held = sync.TryBeginTransaction()!;
        time.Advance(SyncUrgency.Deferred.MaximumWait!.Value);
        app.EndTurn();
        Assert.True(clock.Decides());
        Report();
        held.Dispose();
        Assert.True(SpinWait.SpinUntil(Staged, TimeSpan.FromSeconds(10)));

        // A sealed stage saves what it holds, so a report while it is written waits its own 30 seconds.
        using var sealedStage = new ManualResetEventSlim(); using var release = new ManualResetEventSlim();
        app.SetWake(() => {
            if (Thread.CurrentThread.Name != "Crest sync staging") return;
            sealedStage.Set();
            release.Wait(TimeSpan.FromSeconds(10));
        });
        Report();
        time.Advance(SyncUrgency.Deferred.MaximumWait!.Value);
        app.Drain();
        app.EndTurn();
        Assert.True(sealedStage.Wait(TimeSpan.FromSeconds(10)));
        Report();
        app.Drain();
        clock.Forget();
        release.Set();
        Assert.True(clock.Decides());
        app.EndTurn();
        Assert.True(clock.DecidesNext());
        time.Advance(SyncUrgency.Deferred.Delay);
        app.EndTurn();
        Assert.True(SpinWait.SpinUntil(Staged, TimeSpan.FromSeconds(10)));
        app.SetWake(null);
    }

    [Fact]
    public void ADisposableSeedSessionNeverStages() {
        var fixture = SavedSession(); var session = fixture.Document["session"]!;
        Assert.NotNull(session["disposableSeedMarker"]);
        var (owner, sync) = Syncing(session);

        Rename(owner, session, fixture.Tab, "Seeded edit");
        sync.Flush();

        Assert.Empty(JsonNode.Parse(sync.Snapshot.Read())!["records"]!.AsArray());
    }
}
