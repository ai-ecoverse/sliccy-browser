using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

namespace CrestCore.Tests;

public sealed partial class BrowserContractsTests {
    #region Static Variables

    /// The device that wrote the records a test receives from the cloud.
    private static readonly Guid CloudDevice = Guid.Parse("C10D0000-0000-4000-8000-000000000001");

    #endregion

    #region Actions - Tests

    [Fact]
    public void AMergeIsOnDiskWithItsJournalBeforeItReturnsAndPublishesBothInTheNextDrain() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var tab = Guid.NewGuid();

        var answer = stored.App.Send(new MergeSyncRecords([CloudTab(tab, fixture.Space, clock: 5)]));
        var drained = stored.App.Drain();

        Assert.Empty(answer);
        Assert.Contains(stored.Session.Current.Spaces.Single().Tabs, held => held.Id == tab);
        Assert.Contains(drained, change => change is TabsChanged changed && changed.Updated.Any(updated => updated.Id == tab));
        Assert.IsType<SyncJournalChanged>(drained[^1]);
        var parts = StoredParts(directory.File);
        Assert.True(parts["core"].AsSpan().SequenceEqual(stored.Session.Checkpoint().Read("core")));
        Assert.True(parts["journal"].AsSpan().SequenceEqual(stored.Sync.Snapshot.Read()));
        Assert.Contains(JsonNode.Parse(parts["journal"])!["records"]!.AsArray(),
            record => record!["id"]!["value"]!.GetValue<string>() == tab.ToString("D").ToUpperInvariant());
    }

    [Fact]
    public void AMergeWhoseSaveFailsChangesNeitherTheSessionNorTheJournalNorTheFile() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var (session, journal, parts) = (stored.Session.Current, stored.Sync.Snapshot, StoredParts(directory.File));
        RefuseWrites(directory.File, "journal");

        var refused = Assert.Throws<Rejected>(() => stored.App.Send(new MergeSyncRecords([CloudTab(Guid.NewGuid(), fixture.Space, clock: 5)])));

        Assert.IsType<SaveFailed>(refused.Rejection);
        Assert.Same(session, stored.Session.Current);
        Assert.Same(journal, stored.Sync.Snapshot);
        AssertSameParts(parts, StoredParts(directory.File));
    }

    /// A merge computes holding nothing the host's intents wait for, so an
    /// intent saved with its journal, such as a Space's deletion, finishes
    /// while a merge computes, and the merge then commits on top of it. When
    /// the merge held its journal transaction as it computed, the intent took
    /// the core's lock and waited for that transaction, which the merge never
    /// released, since it waited for the lock to commit.
    [Fact]
    public async Task AnIntentSavedWithItsJournalFinishesWhileAMergeComputesAndTheMergeCommitsAfterIt() {
        var session = SessionOf(SpaceOf(Fixed(100), Fixed(101), tabs: [TabOf(Fixed(102))]),
            SpaceOf(Fixed(200), Fixed(201), "Other", "book", tabs: [TabOf(Fixed(202))]));
        using var directory = new StorageDirectory();
        var ids = new PausingIds();
        // Disposed only once both calls finished: a core that deadlocked never lets go of its lock.
        var stored = StoredSyncing(directory, new JsonObject { ["session"] = Canonical(session) }, ids: ids);
        var operation = Guid.NewGuid();
        var merging = Task.Run(() => {
            ids.PauseNextDraw();
            // Another device deleted both Spaces, so the merge draws the identities of the Space that
            // stands in for them as it computes.
            stored.App.Send(new MergeSyncRecords([Tombstone(SyncRecordKind.Space, Fixed(100), Fixed(100), clock: 5),
                Tombstone(SyncRecordKind.Space, Fixed(200), Fixed(200), clock: 5)]));
        });
        Assert.True(await FinishesSoon(ids.Paused), "The merge never drew an identity as it computed.");

        var deleting = Task.Run(() => stored.App.Send(new BeginDeletingSpace(stored.Workspace, Guid.NewGuid(), Fixed(200), operation)));
        bool deleted = await FinishesSoon(deleting);
        ids.Resume();
        Assert.True(deleted, "The deletion waited for the merge to compute.");
        Assert.True(await FinishesSoon(merging), "The merge never committed after the deletion.");

        var deletions = stored.Session.Current.SpaceDeletions;
        Assert.Contains(deletions, deletion => deletion.Id == operation && deletion.SpaceId == Fixed(200));
        Assert.Contains(deletions, deletion => deletion.SpaceId == Fixed(100));
        stored.Dispose();
    }

    /// An edit made while a merge computes is carried onto the merge, and the
    /// stage the edit queued stages the merged state: the edit stays, and so
    /// does what the merge brought. A stage of the state the edit made, from
    /// before the merge, would bring back the Spaces another device deleted.
    [Fact]
    public async Task AnEditMadeWhileAMergeComputesStaysAndItsStageKeepsWhatTheMergeBrought() {
        var session = SessionOf(SpaceOf(Fixed(100), Fixed(101), tabs: [TabOf(Fixed(102))]),
            SpaceOf(Fixed(200), Fixed(201), "Other", "book", tabs: [TabOf(Fixed(202))]));
        using var directory = new StorageDirectory();
        var ids = new PausingIds();
        // Disposed only once both calls finished: a core that deadlocked never lets go of its lock.
        var stored = StoredSyncing(directory, new JsonObject { ["session"] = Canonical(session) }, ids: ids);
        var merging = Task.Run(() => {
            ids.PauseNextDraw();
            // Another device deleted both Spaces, so the merge draws the identities of the Space that
            // stands in for them as it computes.
            stored.App.Send(new MergeSyncRecords([Tombstone(SyncRecordKind.Space, Fixed(100), Fixed(100), clock: 5),
                Tombstone(SyncRecordKind.Space, Fixed(200), Fixed(200), clock: 5)]));
        });
        Assert.True(await FinishesSoon(ids.Paused), "The merge never drew an identity as it computed.");

        var renaming = Task.Run(() => stored.App.Send(new RenameTab(stored.Workspace, Fixed(100), Fixed(102), "Renamed")));
        bool renamed = await FinishesSoon(renaming);
        ids.Resume();
        Assert.True(renamed, "The edit waited for the merge to compute.");
        Assert.True(await FinishesSoon(merging), "The merge never committed after the edit.");
        stored.Sync.Flush();

        var current = stored.Session.Current;
        Assert.Equal("Renamed", Assert.Single(current.Spaces.Single(space => space.Id == Fixed(100)).Tabs).CustomTitle);
        Assert.Contains(current.SpaceDeletions, deletion => deletion.SpaceId == Fixed(100));
        Assert.Contains(current.SpaceDeletions, deletion => deletion.SpaceId == Fixed(200));
        var records = JsonNode.Parse(stored.Sync.Snapshot.Read())!["records"]!.AsArray();
        bool Deleted(Guid space) => records.Single(record => record!["id"]!["kind"]!.GetValue<string>() == "space"
            && Guid.Parse(record["id"]!["value"]!.GetValue<string>()) == space)!["tombstone"] is not null;
        Assert.True(Deleted(Fixed(100)) && Deleted(Fixed(200)), "A stage from before the merge brought back the deleted Spaces.");
        stored.Dispose();
    }

    /// A merge that meets an edit it cannot carry each time it computes, as one that reorders the Spaces, computes a
    /// last time holding the locks the host's intents take, so it still commits, keeping the edits and what it brought.
    [Fact]
    public async Task AMergeThatKeepsMeetingEditsItCannotCarryComputesOnceMoreHoldingTheLocks() {
        var session = SessionOf(SpaceOf(Fixed(100), Fixed(101), tabs: [TabOf(Fixed(102))]),
            SpaceOf(Fixed(200), Fixed(201), "Other", "book", tabs: [TabOf(Fixed(202))]));
        using var directory = new StorageDirectory();
        var ids = new PausingIds();
        using var stored = StoredSyncing(directory, new JsonObject { ["session"] = Canonical(session) }, ids: ids);
        int merging = -1, reorders = 0, lockedDraws = 0;
        Guid[] order = [Fixed(100), Fixed(200)];
        ids.Drawing = () => {
            if (Environment.CurrentManagedThreadId != Volatile.Read(ref merging)) return;
            if (Monitor.IsEntered(NativeSessionAuthority.Gate)) {
                lockedDraws++;
                return;
            }
            // Another thread reorders the Spaces while the merge computes, which no merge carries, and first
            // renames a tab, which the merge keeps.
            order = [order[1], order[0]];
            bool renames = reorders++ == 0;
            Task.Run(() => {
                if (renames) stored.App.Send(new RenameTab(stored.Workspace, Fixed(100), Fixed(102), "Renamed"));
                stored.App.Send(new ReorderSpaces(stored.Workspace, order));
            }).Wait();
        };

        // Another device deleted both Spaces, so the merge draws the identities of the Space that stands in for them.
        var merge = Task.Run(() => {
            Volatile.Write(ref merging, Environment.CurrentManagedThreadId);
            stored.App.Send(new MergeSyncRecords([Tombstone(SyncRecordKind.Space, Fixed(100), Fixed(100), clock: 5),
                Tombstone(SyncRecordKind.Space, Fixed(200), Fixed(200), clock: 5)]));
        });

        Assert.True(await FinishesSoon(merge), "The merge never committed.");
        Assert.True(reorders >= 3, "The merge carried an edit that reordered the Spaces.");
        Assert.True(lockedDraws > 0, "The merge never computed holding the locks.");
        var current = stored.Session.Current;
        Assert.Equal("Renamed", Assert.Single(current.Spaces.Single(space => space.Id == Fixed(100)).Tabs).CustomTitle);
        Assert.Contains(current.SpaceDeletions, deletion => deletion.SpaceId == Fixed(100));
        Assert.Contains(current.SpaceDeletions, deletion => deletion.SpaceId == Fixed(200));
    }

    /// A merge whose save fails after an intent edited the session keeps what it brought, since taking the merge back
    /// would take the edit with it, and the stage the edit queued records both. Only the merge's own write fails.
    [Fact]
    public async Task AMergeWhoseSaveFailsAfterAnEditKeepsBothAndTheNextStageRecordsThem() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var tab = Guid.NewGuid();
        Task merging;
        using (var holding = SqliteConnection.Open(directory.File, Sqlite.OpenReadWrite)) {
            // The file stays locked, so the merge waits to save once it published what it accepted, for as long as
            // storage's busy timeout.
            holding.Execute("BEGIN IMMEDIATE");
            merging = Task.Run(() => stored.App.Send(new MergeSyncRecords([CloudTab(tab, fixture.Space, clock: 5)])));
            Assert.True(HoldsSoon(() => stored.Session.Current.Spaces.Single().Tabs.Any(held => held.Id == tab)),
                "The merge never published what it accepted.");
            stored.App.Send(new RenameTab(stored.Workspace, fixture.Space, fixture.Tab, "Renamed"));
            RefuseWrites(holding, "core");
            holding.Execute("COMMIT");
        }

        Assert.IsType<SaveFailed>((await Assert.ThrowsAsync<Rejected>(() => merging)).Rejection);
        var tabs = stored.Session.Current.Spaces.Single().Tabs;
        Assert.Contains(tabs, held => held.Id == tab);
        Assert.Equal("Renamed", tabs.Single(held => held.Id == fixture.Tab).CustomTitle);
        AcceptWrites(directory.File);
        stored.Sync.Flush();
        Assert.True(Recorded(JsonNode.Parse(stored.Sync.Snapshot.Read())!, tab), "No stage recorded what the merge brought.");
    }

    /// A merge that arrives while another saves waits for that save and commits on top of it, so the session, the
    /// journal and the file hold what both brought.
    [Fact]
    public async Task AMergeThatArrivesWhileAnotherSavesCommitsOnTopOfIt() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var (first, second) = (Guid.NewGuid(), Guid.NewGuid());
        Task merging, following;
        using (var holding = SqliteConnection.Open(directory.File, Sqlite.OpenReadWrite)) {
            // The file stays locked, so the first merge waits to save once it published what it accepted, for as long
            // as storage's busy timeout.
            holding.Execute("BEGIN IMMEDIATE");
            merging = Task.Run(() => stored.App.Send(new MergeSyncRecords([CloudTab(first, fixture.Space, clock: 5)])));
            Assert.True(HoldsSoon(() => stored.Session.Current.Spaces.Single().Tabs.Any(held => held.Id == first)),
                "The first merge never published what it accepted.");
            following = Task.Run(() => stored.App.Send(new MergeSyncRecords([CloudTab(second, fixture.Space, clock: 6)])));
            Assert.False(SpinWait.SpinUntil(() => following.IsCompleted, TimeSpan.FromMilliseconds(200)),
                "The second merge committed while the first saved.");
            holding.Execute("COMMIT");
        }

        Assert.True(await FinishesSoon(merging), "The first merge never saved.");
        Assert.True(await FinishesSoon(following), "The second merge never committed.");
        var tabs = stored.Session.Current.Spaces.Single().Tabs;
        Assert.Contains(tabs, held => held.Id == first);
        Assert.Contains(tabs, held => held.Id == second);
        var parts = StoredParts(directory.File);
        Assert.True(parts["core"].AsSpan().SequenceEqual(stored.Session.Checkpoint().Read("core")));
        Assert.True(parts["journal"].AsSpan().SequenceEqual(stored.Sync.Snapshot.Read()));
        var journal = JsonNode.Parse(parts["journal"])!;
        Assert.True(Recorded(journal, first) && Recorded(journal, second), "The journal lost what one of the merges brought.");
    }

    /// A merge that deletes a Space another workspace borrows leaves that workspace open until the merge is saved: a
    /// failed save takes the deletion back, and the borrower stays, while a merge that saves closes it.
    [Fact]
    public async Task ABorrowedSpaceTheCloudDeletedClosesOnlyOnceTheMergeIsSaved() {
        var session = SessionOf(SpaceOf(Fixed(100), Fixed(101), tabs: [TabOf(Fixed(102))]),
            SpaceOf(Fixed(200), Fixed(201), "Other", "book", tabs: [TabOf(Fixed(202))]));
        using var directory = new StorageDirectory();
        using var stored = StoredSyncing(directory, new JsonObject { ["session"] = Canonical(session) });
        var borrower = stored.App.Workspace(TestWorkspaces.Opened(stored.App.Send(new BorrowSpace(stored.Workspace, Fixed(200), Fixed(201)))));
        Task Deleting() => Task.Run(() => stored.App.Send(new MergeSyncRecords([Tombstone(SyncRecordKind.Space, Fixed(200), Fixed(200), clock: 5)])));
        bool Deleted() => stored.Session.Current is var current && (current.Space(Fixed(200)) is null || current.PendingDeletion(Fixed(200)) is not null);
        bool PublishesDeletion(IReadOnlyList<Change> changes) => changes.OfType<WorkspaceChanged>()
            .Any(changed => changed.WorkspaceId == stored.Workspace && changed.SpaceDeletions.Any(deletion => deletion.SpaceId == Fixed(200)));
        Task merging;
        using (var holding = SqliteConnection.Open(directory.File, Sqlite.OpenReadWrite)) {
            // The file stays locked, so the merge publishes the deletion, then waits to save. The feed keeps what it
            // published even once its save gives up on the locked file and takes the deletion back.
            holding.Execute("BEGIN IMMEDIATE");
            merging = Deleting();
            Assert.True(PublishesDeletion(DrainUntil(stored.App, PublishesDeletion)), "The merge never published the deletion.");
            Assert.False(borrower.IsReleased, "The borrower closed before the merge was saved.");
            RefuseWrites(holding, "core");
            holding.Execute("COMMIT");
        }

        Assert.IsType<SaveFailed>((await Assert.ThrowsAsync<Rejected>(() => merging)).Rejection);
        Assert.False(Deleted());
        Assert.False(borrower.IsReleased, "A merge that was taken back closed the borrower.");
        AcceptWrites(directory.File);
        await Deleting();
        Assert.True(borrower.IsReleased, "The borrower stayed open once the deletion was saved.");
    }

    /// Records no client of this build's schema reads, and records a newer
    /// build wrote, are left out of a merge and counted in its receipt, and a
    /// merge of nothing else changes nothing. A snapshot that holds one is
    /// refused whole.
    [Fact]
    public void UnreadableCloudRecordsAreSkippedWithAReceiptAndRefuseASnapshot() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        JsonObject Body(SyncRecord record) => JsonNode.Parse(record.Body)!.AsObject();
        SyncRecord With(SyncRecord record, Action<JsonObject> edit) {
            var body = Body(record);
            edit(body);
            return record with { Body = Bytes(body) };
        }
        var cases = new Dictionary<string, (SyncRecord Record, SyncRecordsSkipped Receipt)> {
            ["a body that is no JSON"] = (CloudTab(Guid.NewGuid(), fixture.Space, 5) with { Body = "not json"u8.ToArray() }, new(1, 0)),
            ["a body that is no object"] = (CloudTab(Guid.NewGuid(), fixture.Space, 5) with { Body = "[1,2]"u8.ToArray() }, new(1, 0)),
            ["a payload of another kind"] = (With(CloudTab(Guid.NewGuid(), fixture.Space, 5), body => body["type"] = "folder"), new(1, 0)),
            ["a payload naming another tab"] = (With(CloudTab(Guid.NewGuid(), fixture.Space, 5),
                body => body["value"]!["id"] = SwiftId(Guid.NewGuid())), new(1, 0)),
            ["a payload with no identity"] = (With(CloudTab(Guid.NewGuid(), fixture.Space, 5),
                body => body["value"]!.AsObject().Remove("id")), new(1, 0)),
            ["a Space record naming another Space"] = (CloudSpace(Guid.NewGuid(), Guid.NewGuid(), 5) with { SpaceId = Guid.NewGuid() }, new(1, 0)),
            ["an empty identity"] = (CloudTab(Guid.NewGuid(), fixture.Space, 5) with { Id = Guid.Empty }, new(1, 0)),
            ["a tombstone for no known reason"] = (Tombstone(SyncRecordKind.Tab, Guid.NewGuid(), fixture.Space, 5, reason: "forgotten"), new(1, 0)),
            ["a tombstone deleted at no date"] = (Tombstone(SyncRecordKind.Tab, Guid.NewGuid(), fixture.Space, 5, deletedAt: "soon"), new(1, 0)),
            ["a placement no build knows"] = (With(CloudTab(Guid.NewGuid(), fixture.Space, 5), body => body["value"]!["placement"] = "sideways"),
                new(1, 0)),
            ["an order token no client reads"] = (With(CloudTab(Guid.NewGuid(), fixture.Space, 5), body => body["value"]!["orderToken"] = "zz"),
                new(1, 0)),
            ["a schema before the first"] = (CloudTab(Guid.NewGuid(), fixture.Space, 5) with { Schema = 0 }, new(1, 0)),
            ["a schema a newer build wrote"] = (CloudTab(Guid.NewGuid(), fixture.Space, 5) with { Schema = 4 }, new(0, 1)),
        };
        foreach (var (name, (record, receipt)) in cases) {
            var (session, journal, parts) = (stored.Session.Current, stored.Sync.Snapshot, StoredParts(directory.File));

            var answer = stored.App.Send(new MergeSyncRecords([record]));
            var refused = Assert.Throws<Rejected>(() => stored.App.Send(new MergeCloudSnapshot([record, CloudTab(Guid.NewGuid(), fixture.Space, 5)])));

            Assert.Equal([receipt], answer);
            Assert.True(Same(Invalid(SyncRecordFlaw.UnreadablePayload), refused.Rejection), $"{name}: {refused.Rejection}");
            Assert.Same(session, stored.Session.Current);
            Assert.Same(journal, stored.Sync.Snapshot);
            AssertSameParts(parts, StoredParts(directory.File));
        }
    }

    /// The change token advances whether or not a batch was applied, so a
    /// batch abandoned over one unreadable record would never be offered
    /// again: every other record in it is merged.
    [Fact]
    public void OneUnreadableRecordDoesNotCostTheRestOfItsBatch() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var (first, last) = (Guid.NewGuid(), Guid.NewGuid());

        var answer = stored.App.Send(new MergeSyncRecords([CloudTab(first, fixture.Space, 5),
            CloudTab(Guid.NewGuid(), fixture.Space, 5) with { Body = "not json"u8.ToArray() }, CloudTab(last, fixture.Space, 5)]));

        Assert.Equal([new SyncRecordsSkipped(1, 0)], answer);
        Assert.Contains(stored.Session.Current.Spaces.Single().Tabs, tab => tab.Id == first);
        Assert.Contains(stored.Session.Current.Spaces.Single().Tabs, tab => tab.Id == last);
    }

    /// A tab moved to another Space keeps its identity, so another device
    /// receives it in a Space other than the one it holds it in. The newer
    /// version moves it there, in a batch and in a full pull alike: refusing
    /// it would fail every later batch and every pull meant to recover them.
    [Fact]
    public void ATabMovedToAnotherSpaceMovesThereInABatchAndInAFullPull() {
        foreach (bool fullPull in new[] { false, true }) {
            using var directory = new StorageDirectory();
            var fixture = SavedSession();
            using var stored = StoredSyncing(directory, fixture.Document);
            var destination = Guid.NewGuid();
            stored.App.Send(new MergeSyncRecords([CloudSpace(destination, Guid.NewGuid(), 5)]));
            SyncRecord[] moved = [CloudTab(fixture.Tab, destination, 1_000_000)];

            stored.App.Send(fullPull ? new MergeCloudSnapshot(moved) : new MergeSyncRecords(moved));

            var spaces = stored.Session.Current.Spaces;
            Assert.DoesNotContain(spaces.Single(space => space.Id == fixture.Space).Tabs, tab => tab.Id == fixture.Tab);
            Assert.Contains(spaces.Single(space => space.Id == destination).Tabs, tab => tab.Id == fixture.Tab);
            Assert.Equal(destination, stored.Sync.Snapshot.SpaceOf(SyncRecordKind.Tab.RecordName(fixture.Tab)));
        }
    }

    /// Batches the cloud may send that no rule lets the core take, each
    /// refused by the rule it breaks, never by the net for failures no rule
    /// names, and never as a fault.
    [Fact]
    public void HostileCloudBatchesAreRefusedByTheRuleTheyBreakAndChangeNothing() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var heldFolder = Guid.Parse(fixture.Document["session"]!["spaces"]![0]!["folders"]![0]!["id"]!["rawValue"]!.GetValue<string>());
        var elsewhere = Guid.NewGuid();
        var profile = Guid.NewGuid();
        var folder = Guid.NewGuid();
        var otherFolder = Guid.NewGuid();
        SyncRecord With(SyncRecord record, Action<JsonObject> edit) {
            var body = JsonNode.Parse(record.Body)!.AsObject();
            edit(body);
            return record with { Body = Bytes(body) };
        }
        var many = CloudTab(Guid.NewGuid(), fixture.Space, 5);
        var cases = new Dictionary<string, (IReadOnlyList<SyncRecord> Records, Rejection Expected)> {
            ["more records than a journal keeps"] = ([.. Enumerable.Repeat(many, NativeSyncJournal.MaximumRecords + 1)],
                Invalid(SyncRecordFlaw.TooManyRecords)),
            ["two records with one identity"] = ([CloudTab(elsewhere, fixture.Space, 5), CloudTab(elsewhere, fixture.Space, 6)],
                Invalid(SyncRecordFlaw.DuplicateRecord)),
            ["a folder the journal holds in another Space"] = ([CloudFolder(heldFolder, Guid.NewGuid(), parent: null, 5)],
                Invalid(SyncRecordFlaw.ChangedSpace)),
            ["two Spaces with one profile"] = ([CloudSpace(Guid.NewGuid(), profile, 5), CloudSpace(Guid.NewGuid(), profile, 5)],
                Invalid(SyncRecordFlaw.SharedProfile)),
            ["a Space under another profile"] = ([CloudSpace(fixture.Space, Guid.NewGuid(), ulong.MaxValue / 2)],
                Invalid(SyncRecordFlaw.ProfileChanged)),
            ["more pinned tabs than a Space holds"] = ([.. Enumerable.Range(0, TabPlacement.PinnedCapacity + 1).Select(index =>
                With(CloudTab(Guid.NewGuid(), fixture.Space, 5), body => body["value"]!["placement"] = TabPlacement.Pinned.Name))],
                Invalid(SyncRecordFlaw.TooManyPinnedTabs)),
            ["folders inside each other"] = ([CloudFolder(folder, fixture.Space, parent: otherFolder, 5),
                CloudFolder(otherFolder, fixture.Space, parent: folder, 5)], Invalid(SyncRecordFlaw.InvalidFolderHierarchy)),
            ["a tab in another Space's folder"] = ([CloudSpace(elsewhere, profile, 5), CloudFolder(folder, elsewhere, parent: null, 5),
                With(CloudTab(Guid.NewGuid(), fixture.Space, 5), body => {
                    body["value"]!["placement"] = TabPlacement.Saved.Name;
                    body["value"]!["folderID"] = SwiftId(folder);
                })], Invalid(SyncRecordFlaw.DanglingFolder)),
            ["a clock no later version can follow"] = ([CloudTab(Guid.NewGuid(), fixture.Space, ulong.MaxValue)],
                new SyncStagingRefused(SyncStagingFailure.ClockExhausted)),
        };
        foreach (var (name, (records, expected)) in cases) {
            var (session, journal, parts) = (stored.Session.Current, stored.Sync.Snapshot, StoredParts(directory.File));

            var refused = Record.Exception(() => stored.App.Send(new MergeSyncRecords(records)));

            Assert.True(refused is Rejected rejected && Same(expected, rejected.Rejection), $"{name}: {refused}");
            Assert.Same(session, stored.Session.Current);
            Assert.Same(journal, stored.Sync.Snapshot);
            AssertSameParts(parts, StoredParts(directory.File));
        }
    }

    [Fact]
    public void ASeedTakesTheCloudOnceAndIsLeftAloneAfterwards() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        Assert.NotNull(fixture.Document["session"]!["disposableSeedMarker"]);
        using var stored = StoredSyncing(directory, fixture.Document, keepsSeed: true);
        var cloud = Guid.NewGuid();

        stored.App.Send(new ReplaceSeedWithCloudRecords([CloudSpace(cloud, Guid.NewGuid(), 5), CloudTab(Guid.NewGuid(), cloud, 5)]));
        var replaced = stored.Session.Current;
        stored.App.Send(new ReplaceSeedWithCloudRecords([CloudSpace(Guid.NewGuid(), Guid.NewGuid(), 6)]));

        Assert.Null(replaced.DisposableSeedMarker);
        Assert.Equal(cloud, Assert.Single(replaced.Spaces).Id);
        Assert.Same(replaced, stored.Session.Current);
    }

    /// Turning Crest Passwords on or off for a Space puts that choice, and when
    /// it was made, in the Space's record; where the Space keeps its passwords
    /// stays out of it.
    [Fact]
    public void TurningCrestPasswordsOnOrOffReachesTheSpacesRecordButWhereItKeepsThemDoesNot() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var kept = stored.Session.Current.Spaces.Single(space => space.Id == fixture.Space).Settings.CredentialPreferences;

        stored.App.Send(new SetCredentialPreferences(stored.Workspace, fixture.Space,
            kept with { SyncsCrestPasswordsWithICloud = !kept.SyncsCrestPasswordsWithICloud }));
        stored.Sync.Flush();
        Assert.Null(SpaceRecordValue(stored.Sync, fixture.Space)["credentialsEnabled"]);

        stored.App.Send(new SetCredentialPreferences(stored.Workspace, fixture.Space, kept with { IsEnabled = !kept.IsEnabled }));
        stored.Sync.Flush();
        var value = SpaceRecordValue(stored.Sync, fixture.Space);

        Assert.Equal(!kept.IsEnabled, value["credentialsEnabled"]!.GetValue<bool>());
        Assert.NotNull(value["credentialsEnabledModifiedAt"]);
        Assert.DoesNotContain("syncsCrestPasswordsWithICloud", value.ToJsonString(), StringComparison.Ordinal);
        Assert.DoesNotContain("alsoOffersSaveToSystemPasswords", value.ToJsonString(), StringComparison.Ordinal);
    }

    /// A merge that lands before the stage of a folder's deletion runs still
    /// deletes the folder's record as the person did, so the folder stays
    /// deleted on every device.
    [Fact]
    public void AMergeKeepsTheReasonOfADeletionItStagesInsteadOfItsQueuedStage() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var folder = SpaceId(fixture.Document["session"]!["spaces"]![0]!["folders"]![0]!);

        stored.App.Send(new DeleteFolder(stored.Workspace, fixture.Space, folder));
        stored.App.Send(new MergeSyncRecords([CloudTab(Guid.NewGuid(), fixture.Space, clock: 5)]));

        Assert.Equal("explicitDelete", FolderTombstoneReason(stored.Sync, folder));
        Assert.DoesNotContain(stored.Session.Current.Spaces.Single().Folders, held => held.Id == folder);
    }

    [Fact]
    public void RecordsToUploadNamesTheRecordsTheJournalNoLongerHoldsAsGone() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var tab = new SyncRecordReference(SyncRecordKind.Tab, fixture.Tab);
        var space = new SyncRecordReference(SyncRecordKind.Space, fixture.Space);
        var unknown = new SyncRecordReference(SyncRecordKind.Tab, Guid.NewGuid());
        var archived = new SyncRecordReference(SyncRecordKind.Archive, fixture.Tab);

        var batch = stored.App.Query(new RecordsToUpload([tab, unknown, space, archived]));

        Assert.Equal([tab, space], batch.Records.Select(record => new SyncRecordReference(record.Kind, record.Id)));
        Assert.Equal([unknown, archived], batch.Gone);
        Assert.All(batch.Records, record => Assert.False(record.IsTombstone));
        Assert.Equal(fixture.Space, batch.Records[0].SpaceId);
    }

    /// The cloud holds the same content when it holds the same records, each
    /// in its Space with an equivalent payload or tombstone, whatever versions
    /// wrote them.
    [Fact]
    public void ACloudComparisonMatchesTheSameContentWhateverItsVersionsAndCountsBothSides() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        using var stored = StoredSyncing(directory, fixture.Document);
        var device = stored.App.Query(new RecordsToUpload(stored.App.Query(new PendingUploads()).Records)).Records;
        var cloud = device.Select(record => record with { Version = new(record.Version.Clock + 7, CloudDevice) }).ToList();
        int tab = cloud.FindIndex(record => record.Kind == SyncRecordKind.Tab);
        var retitled = JsonNode.Parse(cloud[tab].Body)!.AsObject();
        retitled["value"]!["title"] = "Another title";

        var same = stored.App.Query(new CloudComparison(cloud));
        var edited = stored.App.Query(new CloudComparison([.. cloud.Select((record, index) =>
            index == tab ? record with { Body = Bytes(retitled) } : record)]));
        var deleted = stored.App.Query(new CloudComparison([.. cloud.Select((record, index) =>
            index == tab ? Tombstone(record.Kind, record.Id, record.SpaceId, record.Version.Clock) : record)]));
        var missing = stored.App.Query(new CloudComparison([.. cloud.Where((_, index) => index != tab)]));

        Assert.Equal(new CloudContentComparison(true, device.Count, device.Count, 1, 1), same);
        Assert.False(edited.Matches);
        Assert.False(deleted.Matches);
        Assert.Equal(new CloudContentComparison(false, device.Count, device.Count - 1, 1, 1), missing);
    }

    /// A first launch's disposable seed uploads nothing, even when the journal
    /// it carried holds records waiting to upload.
    [Fact]
    public void ADisposableSeedUploadsNothingOfTheJournalItCarried() {
        using var directory = new StorageDirectory();
        var fixture = SavedSession();
        var carried = SyncTabRecord(Guid.NewGuid(), fixture.Space, 9, Guid.NewGuid());
        using var stored = StoredSyncing(directory, fixture.Document, keepsSeed: true, journal: JournalDocument(carried));
        var reference = new SyncRecordReference(SyncRecordKind.Tab, Guid.Parse(carried["id"]!["value"]!.GetValue<string>()));

        Assert.Empty(stored.App.Query(new PendingUploads()).Records);
        Assert.Equal([reference], stored.App.Query(new RecordsToUpload([reference])).Gone);
        Assert.Equal(new CloudContentComparison(true, 0, 0, 0, 0), stored.App.Query(new CloudComparison([])));
        stored.App.Drain();
        stored.App.Send(new AcknowledgeUploads([]));
        Assert.Equal(0, stored.App.Drain().OfType<SyncJournalChanged>().Single().PendingRecords);
    }

    #endregion

    #region Actions - Fixtures

    /// The value of `space`'s record in the journal `sync` holds.
    private static JsonObject SpaceRecordValue(NativeSyncAuthority sync, Guid space) =>
        JsonNode.Parse(sync.Snapshot.Read())!["records"]!.AsArray()
            .Single(record => record!["id"]!["kind"]!.GetValue<string>() == "space"
                && Guid.Parse(record["id"]!["value"]!.GetValue<string>()) == space)!["payload"]!["value"]!.AsObject();

    /// Why the journal `sync` holds deletes `folder`'s record, or null while it
    /// holds no tombstone for it.
    private static string? FolderTombstoneReason(NativeSyncAuthority sync, Guid folder) =>
        JsonNode.Parse(sync.Snapshot.Read())!["records"]!.AsArray()
            .Single(record => record!["id"]!["kind"]!.GetValue<string>() == "folder"
                && Guid.Parse(record["id"]!["value"]!.GetValue<string>()) == folder)!["tombstone"]?["reason"]?.GetValue<string>();

    /// A core keeping `document` in its file, with `journal` when there is one
    /// and without its seed marker unless it `keepsSeed`, opened as a launch
    /// opens it once its launch stage settled.
    private sealed record StoredSync(CrestApp App, Guid Workspace, NativeSessionAuthority Session, NativeSyncAuthority Sync)
        : IDisposable {
        public void Dispose() => App.Dispose();
    }

    private static StoredSync StoredSyncing(StorageDirectory directory, JsonObject document, bool keepsSeed = false,
        JsonObject? journal = null, IClock? clock = null, IIdSource? ids = null) {
        var session = document["session"]!.AsObject();
        if (!keepsSeed) session.Remove("disposableSeedMarker");
        var configuration = new AppConfiguration(directory.Path, DevicePlatform.Desktop);
        var app = clock is null && ids is null ? new CrestApp(configuration)
            : new CrestApp(configuration, clock ?? new SystemClock(), ids ?? new TestIds());
        var answered = app.Send(Adoption(session, journal));
        var (workspace, opened) = TestWorkspaces.OpenStored(app);
        var sync = app.StoredSync!;
        sync.Flush();
        _ = DrainUntil(app, changes => changes.OfType<Saved>().Any(), [.. answered, .. opened]);
        return new(app, workspace, app.Workspace(workspace), sync);
    }

    /// Whether `condition` holds within ten seconds, watched on the test's own thread. A merge's save waits for a
    /// file the test holds only as long as storage's busy timeout, then takes the merge back, and a test that awaited
    /// here would go on only once the runner had a thread free, which a busy runner may not have for that long.
    private static bool HoldsSoon(Func<bool> condition) => SpinWait.SpinUntil(condition, TimeSpan.FromSeconds(10));

    /// Whether `journal` holds a record of the item `id` names.
    private static bool Recorded(JsonNode journal, Guid id) => journal["records"]!.AsArray()
        .Any(record => record!["id"]!["value"]!.GetValue<string>() == id.ToString("D").ToUpperInvariant());

    /// Whether `task` finishes within ten seconds; what it threw is thrown here.
    private static async Task<bool> FinishesSoon(Task task) {
        try {
            await task.WaitAsync(TimeSpan.FromSeconds(10));
            return true;
        } catch (TimeoutException) {
            return false;
        }
    }

    private static InvalidSyncRecords Invalid(SyncRecordFlaw flaw) => new(flaw, null);

    /// Whether `actual` is the rejection `expected` names, whatever subject it
    /// names.
    private static bool Same(Rejection expected, Rejection actual) => (expected, actual) switch {
        (InvalidSyncRecords wanted, InvalidSyncRecords refused) => wanted.Flaw == refused.Flaw,
        _ => expected == actual
    };

    private static SyncRecord CloudTab(Guid id, Guid space, ulong clock) => new(SyncRecordKind.Tab, id, space,
        new SyncVersion(clock, CloudDevice), Schema: 1, Bytes(new JsonObject {
            ["type"] = "tab",
            ["value"] = new JsonObject {
                ["id"] = SwiftId(id),
                ["spaceID"] = SwiftId(space),
                ["title"] = "From the cloud",
                ["url"] = "https://cloud.example/" + id.ToString("N"),
                ["symbol"] = "globe",
                ["placement"] = "current",
                ["lastActivatedAt"] = 800000050.0,
                ["orderToken"] = "8000000000000000"
            }
        }), IsTombstone: false);

    private static SyncRecord CloudSpace(Guid id, Guid profile, ulong clock, JsonObject? browsingPreferences = null) {
        var value = new JsonObject {
            ["id"] = SwiftId(id),
            ["profileID"] = profile.ToString("D").ToUpperInvariant(),
            ["name"] = "From the cloud",
            ["symbol"] = "cloud",
            ["accent"] = "teal",
            ["orderToken"] = "8000000000000000",
            ["splitGroups"] = new JsonArray()
        };
        if (browsingPreferences is not null) value["browsingPreferences"] = browsingPreferences;
        return new(SyncRecordKind.Space, id, id, new SyncVersion(clock, CloudDevice), Schema: 1,
            Bytes(new JsonObject { ["type"] = "space", ["value"] = value }), IsTombstone: false);
    }

    private static SyncRecord CloudFolder(Guid id, Guid space, Guid? parent, ulong clock) {
        var value = new JsonObject {
            ["id"] = SwiftId(id),
            ["spaceID"] = SwiftId(space),
            ["title"] = "Cloud folder",
            ["location"] = "saved",
            ["orderToken"] = "8000000000000000"
        };
        if (parent is { } folder) value["parentID"] = SwiftId(folder);
        return new(SyncRecordKind.Folder, id, space, new SyncVersion(clock, CloudDevice), Schema: 1,
            Bytes(new JsonObject { ["type"] = "folder", ["value"] = value }), IsTombstone: false);
    }

    private static SyncRecord Tombstone(SyncRecordKind kind, Guid id, Guid space, ulong clock, string reason = "explicitDelete",
        JsonNode? deletedAt = null) => new(kind, id, space, new SyncVersion(clock, CloudDevice), Schema: 1,
        Bytes(new JsonObject { ["reason"] = reason, ["deletedAt"] = deletedAt ?? 800000060.0 }), IsTombstone: true);

    #endregion
}
