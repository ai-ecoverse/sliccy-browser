using System.Text;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

/// The library's files: moving a session file into them, an action that
/// changes several, a file that is gone or damaged, and what a version from
/// before the library finds and brings back.
public sealed class LibraryTests {
    #region Actions - Making a library

    [Fact]
    public void AMoveThatStoppedStartsOverFromTheSessionFile() {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        var original = StoredParts(directory.File);
        // What a move that stopped leaves: files that never became the library.
        Directory.CreateDirectory(directory.Library + ".partial");
        File.WriteAllText(Path.Combine(directory.Library + ".partial", LibraryFile.Spaces.FileName), "half written");

        using (var app = Launch(directory)) Assert.Equal([12, 8], Session(app).Spaces.Select(space => space.Tabs.Count));

        AssertSameParts(original, StoredParts(directory.File));
        Assert.False(Directory.Exists(directory.Library + ".partial"));
    }

    [Fact]
    public void ASessionAnOlderVersionStartedTakesThePlaceOfALibraryThatNeverHeldOne() {
        using var directory = new StorageDirectory();
        Launch(directory).Dispose();
        InstalledFile(directory);

        using var app = Launch(directory);

        Assert.Equal([12, 8], Session(app).Spaces.Select(space => space.Tabs.Count));
    }

    [Fact]
    public void ALibraryANewerVersionWroteIsRefusedAndLeftAsItIs() {
        foreach (var file in LibraryFile.All) {
            using var directory = new StorageDirectory();
            InstalledFile(directory);
            Launch(directory).Dispose();
            using (var newer = SqliteConnection.Open(directory.InLibrary(file), Sqlite.OpenReadWrite))
                newer.Execute($"PRAGMA user_version={Library.Version + 1}");
            var before = LibraryFile.All.Select(kept => File.ReadAllBytes(directory.InLibrary(kept))).ToArray();

            Assert.IsType<StorageFromNewerApp>(Assert.Throws<Rejected>(() => Launch(directory)).Rejection);

            Assert.Equal(before, LibraryFile.All.Select(kept => File.ReadAllBytes(directory.InLibrary(kept))));
        }
    }

    #endregion

    #region Actions - Several files

    [Fact]
    public void AClosedTabReachesTheArchiveAtTheNextLaunchWhenTheProcessStopsBetweenTheTwoFiles() {
        using var directory = new StorageDirectory();
        using var stopped = new StorageDirectory();
        var fixture = SavedSession();
        var open = fixture.Document["session"]!["spaces"]![0]!["tabs"]![0]!.AsObject();
        open["placement"] = "current";
        foreach (string filed in new[] { "folderID", "savedURL", "splitGroupID" }) open.Remove(filed);
        using var stored = StoredSyncing(directory, fixture.Document);
        using (var archive = SqliteConnection.Open(directory.InLibrary(LibraryFile.Archive), Sqlite.OpenReadWrite)) RefuseWrites(archive, "1");

        stored.App.Send(new CloseTab(stored.Workspace, Guid.NewGuid(), fixture.Space, fixture.Tab));
        stored.Sync.Flush();
        var journal = stored.Sync.Snapshot.Read();
        CopyFolder(directory.Path, stopped.Path);
        using (var archive = SqliteConnection.OpenStored(stopped.InLibrary(LibraryFile.Archive)))
            Assert.DoesNotContain(archive.ReadEntries(), entry => entry.Key == fixture.Tab.ToString("D").ToUpperInvariant());
        AcceptWrites(stopped, LibraryFile.Archive);

        using var relaunched = Launch(stopped);

        var space = Session(relaunched).Spaces.Single(space => space.Id == fixture.Space);
        Assert.DoesNotContain(space.Tabs, tab => tab.Id == fixture.Tab);
        Assert.Contains(space.ArchivedTabs, archived => archived.Tab.Id == fixture.Tab);
        Assert.Equal(journal, StoredParts(stopped)["journal"]);
    }

    #endregion

    #region Actions - Damage

    /// What the file held comes back from its last good copy, or is gone, and
    /// neither ever counts as something the person deleted.
    [Fact]
    public void AFileThatIsGoneOrDamagedGivesWayToItsLastGoodCopyOrAnEmptyOneAndDeletesNothing() {
        foreach (var file in new[] { LibraryFile.History, LibraryFile.Archive, LibraryFile.Device })
            foreach (bool gone in new[] { true, false })
                foreach (bool copied in new[] { true, false }) {
                    string told = $"{file.Name}, {(gone ? "gone" : "damaged")}, {(copied ? "with a copy" : "without one")}";
                    using var directory = new StorageDirectory();
                    InstalledFile(directory);
                    string identity;
                    SessionState before;
                    using (var app = Launch(directory)) {
                        before = Session(app);
                        identity = app.StoredSync!.Snapshot.DeviceId.ToString();
                    }
                    if (!copied) Directory.Delete(directory.Library + ".recovery", recursive: true);
                    if (gone) File.Delete(directory.InLibrary(file));
                    else File.WriteAllText(directory.InLibrary(file), "not a library file");
                    // SQLite on a Mac leaves the log beside a file it closes.
                    bool left = SessionStorage.WithSidecars(directory.InLibrary(file)).Any(File.Exists);

                    using var mended = Launch(directory);

                    var after = Session(mended);
                    bool lost = !copied && file == LibraryFile.History;
                    Assert.True(before.Spaces.Select(space => space.Tabs.Count).SequenceEqual(after.Spaces.Select(space => space.Tabs.Count)), told);
                    Assert.True(after.Spaces.Select(space => space.History.Count).SequenceEqual(lost ? [0, 0] : [13, 12]), told);
                    mended.StoredSync!.Flush();
                    Assert.True(!Encoding.UTF8.GetString(mended.StoredSync.Snapshot.Read()).Contains("explicitDelete", StringComparison.Ordinal), told);
                    Assert.True(file.HoldsSession == (identity != mended.StoredSync.Snapshot.DeviceId.ToString()), told);
                    Assert.True(File.Exists(directory.CloudRecovery), told);
                    Assert.True(Directory.GetDirectories(directory.Path, "Recovery-*").Length == (left ? 1 : 0), told);
                    var window = mended.Send(new OpenWindow(Guid.NewGuid(), TestWorkspaces.OpenStored(mended).Workspace, Saved: true, null, null, [], RestoresTabs: true));
                    Assert.True(window.Concat(mended.Drain()).Contains(new NoticeDue(ToastNotice.LibraryRestored)), told);
                }
    }

    #endregion

    #region Actions - Older versions

    /// The copy an older version opens is the session as it is, and holds
    /// nothing the person removed, not even in bytes SQLite no longer uses.
    [Fact]
    public void WhatThePersonRemovesLeavesTheCopyOlderVersionsOpen() {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        string address;
        var original = StoredParts(directory.File);
        using (var app = Launch(directory)) {
            var (workspace, _) = TestWorkspaces.OpenStored(app);
            var space = app.Workspace(workspace).Current.Spaces[0];
            address = space.History[0].Url;
            app.Send(new RemoveHistoryAddress(workspace, space.Id, address));
        }

        var (copy, library) = (StoredParts(directory.File), StoredParts(directory));
        Assert.DoesNotContain(address, Encoding.UTF8.GetString([.. copy.Where(part => part.Key != "core").SelectMany(part => part.Value)]), StringComparison.Ordinal);
        foreach (var (part, data) in library.Where(part => part.Key != "journal")) Assert.Equal(data, copy[part]);
        Assert.NotEqual(Identity(library), Identity(copy));
        Assert.NotEqual(Identity(original), Identity(copy));
        Assert.True(File.Exists(directory.File + ".cloud-recovery"));

        static string Identity(Dictionary<string, byte[]> parts) =>
            System.Text.Json.Nodes.JsonNode.Parse(parts["journal"])!["deviceID"]!.GetValue<string>();
    }

    [Fact]
    public void WhatThePersonRemovesLeavesTheCopyBeforeAProcessThatNeverClosesTheLibraryEnds() {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        using var app = Launch(directory);
        var (workspace, _) = TestWorkspaces.OpenStored(app);
        var space = app.Workspace(workspace).Current.Spaces[0];
        app.Send(new RemoveHistoryAddress(workspace, space.Id, space.History[0].Url));
        app.StoredSync!.Flush();
        Assert.True(SpinWait.SpinUntil(() => app.Query(new PendingSave()).Revision is null, TimeSpan.FromSeconds(10)));

        app.Send(new LeaveLibrary());

        var part = StoragePart.History(space.Id).Name;
        Assert.Equal(StoredParts(directory)[part], StoredParts(directory.File)[part]);
    }

    /// The library's own files hold nothing the person removed either, logs
    /// included, while the app runs on, whether or not it was ever set up to sync.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void WhatThePersonRemovesLeavesTheLibrarysLogs(bool syncs) {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        if (!syncs) {
            using var file = SqliteConnection.Open(directory.File, Sqlite.OpenReadWrite);
            file.Execute($"DELETE FROM checkpoint WHERE part = '{StoragePart.Journal.Name}'");
        }
        using var app = Launch(directory);
        var (workspace, _) = TestWorkspaces.OpenStored(app);
        var space = app.Workspace(workspace).Current.Spaces[0];
        string address = space.History[0].Url;
        Assert.True(Holds(LibraryFile.History));
        // A launch empties the logs once by itself, after ten seconds.
        Thread.Sleep(TimeSpan.FromSeconds(11));
        app.Send(new RemoveHistoryAddress(workspace, space.Id, address));
        // The journal holds the visit until it stages the removal, which may take a while.
        if (syncs) {
            Thread.Sleep(TimeSpan.FromSeconds(3));
            app.StoredSync!.Flush();
        }

        Assert.True(SpinWait.SpinUntil(() => !LibraryFile.All.Any(Holds), TimeSpan.FromSeconds(30)));

        bool Holds(LibraryFile file) => new[] { "", SessionStorage.WalSuffix }.Select(suffix => directory.InLibrary(file) + suffix).Where(File.Exists).Any(path => {
            using var stored = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            using var bytes = new MemoryStream();
            stored.CopyTo(bytes);
            return bytes.ToArray().AsSpan().IndexOf(Encoding.UTF8.GetBytes(address)) >= 0;
        });
    }

    [Fact]
    public void WhatAnOlderVersionChangedComesBackBesideWhatChangedHere() {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        // Pages with a local address never sync, so the file starts with two that do.
        Older(directory, session => {
            var space = session.Spaces[0];
            var synced = space.Tabs.Take(2).Select((tab, index) => tab with { Url = $"https://example.com/{index}", SavedUrl = null });
            return session with { Spaces = [space with { Tabs = [.. synced, .. space.Tabs.Skip(2)] }, .. session.Spaces.Skip(1)] };
        });
        Guid here, there;
        using (var app = Launch(directory)) {
            var (workspace, _) = TestWorkspaces.OpenStored(app);
            var space = app.Workspace(workspace).Current.Spaces[0];
            (here, there) = (space.Tabs[0].Id, space.Tabs[1].Id);
            app.Send(new RenameTab(workspace, space.Id, here, "Renamed here"));
        }
        var (opened, local) = (Guid.NewGuid(), Guid.NewGuid());
        Older(directory, session => {
            var space = session.Spaces[0];
            var renamed = space.Tabs[1] with { CustomTitle = "Renamed there", TitleModifiedAt = DateTimeOffset.UtcNow };
            var fresh = space.Tabs[1] with { Id = opened, CustomTitle = "Opened there" };
            var unsynced = space.Tabs[2] with { Id = local, CustomTitle = "Never syncs" };
            return session with { Spaces = [space with { Tabs = [space.Tabs[0], renamed, .. space.Tabs.Skip(2), fresh, unsynced] }, .. session.Spaces.Skip(1)] };
        });

        for (int launch = 0; launch < 2; launch++) {
            using var app = Launch(directory);
            var tabs = Session(app).Spaces[0].Tabs;
            Assert.Equal("Renamed here", tabs.Single(tab => tab.Id == here).CustomTitle);
            Assert.Equal("Renamed there", tabs.Single(tab => tab.Id == there).CustomTitle);
            Assert.Equal("Opened there", tabs.Single(tab => tab.Id == opened).CustomTitle);
            Assert.Equal("Never syncs", tabs.Single(tab => tab.Id == local).CustomTitle);
            Assert.Equal(14, tabs.Count);
        }
    }

    /// A phone ends the app without closing the library, so going back to an
    /// older version within a day opens the file as that version left it,
    /// without the device tables this version added.
    [Fact]
    public void WhatAnOlderVersionChangedComesBackBeforeThisOneEverWroteTheCopy() {
        using var directory = new StorageDirectory();
        using var stopped = new StorageDirectory();
        InstalledFile(directory);
        using (var app = Launch(directory)) {
            _ = TestWorkspaces.OpenStored(app);
            CopyFolder(directory.Path, stopped.Path);
        }
        var opened = Guid.NewGuid();
        Older(stopped, session => {
            var space = session.Spaces[0];
            return session with { Spaces = [space with { Tabs = [.. space.Tabs, space.Tabs[1] with { Id = opened, CustomTitle = "Opened there" }] }, .. session.Spaces.Skip(1)] };
        });

        using var again = Launch(stopped);

        Assert.Equal("Opened there", Session(again).Spaces[0].Tabs.Single(tab => tab.Id == opened).CustomTitle);
        Assert.Empty(Directory.GetDirectories(stopped.Path, "Recovery-*"));
    }

    [Fact]
    public void WhatAnOlderVersionRemovedStaysRemovedAndTheSessionOpens() {
        // What the person does in the older version: closes the last tab, the first one, every one, or one after opening another, or deletes a Space.
        Func<SessionState, SessionState>[] edits = [
            session => Closing(session, index => index == 1),
            session => Closing(session, index => index == 0),
            session => Closing(session, index => true),
            session => Closing(Opening(session), index => index == 0),
            session => session with { Spaces = [.. session.Spaces.Skip(1)], DefaultSpaceId = session.Spaces[1].Id },
            session => session with { Spaces = [.. session.Spaces.SkipLast(1)], DefaultSpaceId = session.Spaces[0].Id }
        ];
        foreach (var edit in edits) {
            using var directory = new StorageDirectory();
            InstalledFile(directory);
            // The first Space holds two open pages that sync.
            Older(directory, session => Closing(session with {
                Spaces = [
                    session.Spaces[0] with {
                        Tabs = [.. session.Spaces[0].Tabs.Select((tab, index) => tab with {
                            Url = $"https://example.com/{index}", SavedUrl = null, Placement = TabPlacement.Current, FolderId = null, SplitGroupId = null
                        })]
                    },
                    .. session.Spaces.Skip(1),
                    SpaceTemplate.Ordinary.Make(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid, number: 9, DateTimeOffset.UtcNow)
                ]
            }, index => index > 1));
            using (var app = Launch(directory)) {
                _ = TestWorkspaces.OpenStored(app);
                Assert.Equal(2, Session(app).Spaces[0].Tabs.Count);
            }
            SessionState left = null!;
            Older(directory, session => left = edit(session));

            for (int launch = 0; launch < 2; launch++) {
                using var app = Launch(directory);
                var held = Session(app);
                Assert.Equal(left.Spaces.Select(space => space.Id).Order(), held.Spaces.Select(space => space.Id).Except(held.DeletingSpaceIds).Order());
                // A merge gives a Space left with no tab a page of its own.
                foreach (var space in left.Spaces.Where(space => space.Tabs.Count > 0))
                    Assert.Equal(space.Tabs.Select(tab => tab.Id).Order(), held.Space(space.Id)!.Tabs.Select(tab => tab.Id).Order());
                Assert.Empty(held.Spaces.SelectMany(space => space.Tabs.Select(tab => tab.Id)).Intersect(left.Spaces[0].ArchivedTabs.Select(archived => archived.Tab.Id)));
                Assert.DoesNotContain(TestWorkspaces.OpenStored(app).Answer, change => change is TabCopied);
            }
        }

        static SessionState Opening(SessionState session) => session with {
            Spaces = [session.Spaces[0] with { Tabs = [.. session.Spaces[0].Tabs, session.Spaces[0].Tabs[0] with { Id = Guid.NewGuid() }] }, .. session.Spaces.Skip(1)]
        };
        static SessionState Closing(SessionState session, Func<int, bool> closes) {
            var space = session.Spaces[0];
            var closed = space.Tabs.Where((_, index) => closes(index)).ToArray();
            return session with {
                Spaces = [
                    space with {
                        Tabs = [.. space.Tabs.Except(closed)],
                        ArchivedTabs = [.. closed.Select(tab => new ArchivedTabState(tab, DateTimeOffset.UtcNow, ArchiveReason.Closed)), .. space.ArchivedTabs]
                    },
                    .. session.Spaces.Skip(1)
                ]
            };
        }
    }

    [Fact]
    public void AnOlderVersionIsNotToldThatThisOneEndedWhileItReopenedItsPages() {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        using (var app = Launch(directory)) {
            _ = TestWorkspaces.OpenStored(app);
            // The process ends before the pages settle, once the copy was written.
            app.Send(new BeginReopeningPages());
        }

        using (var copy = SqliteConnection.OpenStored(directory.File)) Assert.Equal(0, copy.ReadDevice(WindowButtonsRule.Caption).EarlyEnds);
        using var again = Launch(directory);
        Assert.True(again.Query(new LaunchWindows(LaunchEnvironment.Installed)).QuitWhileReopening);
    }

    /// A phone may have no block of memory the size of a large journal, so the
    /// copy takes it a piece at a time.
    [Fact]
    public void ALargeJournalReachesTheCopyWithoutBeingHeldWhole() {
        using var directory = new StorageDirectory();
        var session = SeedSession();
        var space = session.Spaces[0];
        session = session with {
            Spaces = [space with {
                History = [.. Enumerable.Range(0, 5000).Select(index => space.History[0] with {
                    Id = Guid.NewGuid(), Url = $"https://example.com/{index}/{new string('a', 800)}"
                })]
            }]
        };
        var journal = NativeSyncJournal.Fresh(Guid.NewGuid()).Stage(session, SyncDeletionReason.ExplicitDelete, now: 0);
        byte[] whole = journal.Read();
        using var file = SqliteConnection.Open(directory.File, Sqlite.OpenReadWrite | Sqlite.OpenCreate);
        file.CreateSessionTables();

        long before = GC.GetAllocatedBytesForCurrentThread();
        file.InTransaction(() => journal.Write(file));
        string digest = file.DigestPart(StoragePart.Journal.Name);
        long taken = GC.GetAllocatedBytesForCurrentThread() - before;

        Assert.Equal(whole, file.Read(StoragePart.Journal.Name));
        Assert.Equal(Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(whole)), digest);
        Assert.True(taken < whole.Length / 2, $"Storing a journal of {whole.Length} bytes took {taken}.");
    }

    /// The copy is only a spare: whatever fails while it is written, the app
    /// goes on, and the library and the copy stay as they were.
    [Fact]
    public void ACopyThatCannotBeMadeLeavesTheAppTheLibraryAndTheCopy() {
        using var directory = new StorageDirectory();
        InstalledFile(directory);
        using (var app = Launch(directory)) _ = TestWorkspaces.OpenStored(app);
        var copy = StoredParts(directory.File);
        SessionState kept;
        using (var storage = SessionStorage.Open(directory.Path, WindowButtonsRule.Caption, _ => { }, out var loaded, out _)) {
            // No session file can hold a Space twice, which fails as nothing the disk does.
            var space = loaded.Session!.Spaces[0] with { History = [] };
            kept = loaded.Session with { Spaces = [space, space] };
            storage.Save(kept, revision: 1);
            storage.LeaveOlderCopy();
        }

        AssertSameParts(copy, StoredParts(directory.File));
        Assert.Equal(kept.Spaces.Count, StoredLibrary(directory).Ledger.Session!.Spaces.Count);
    }

    #endregion

    #region Actions - Fixtures

    private static CrestApp Launch(StorageDirectory directory) => new(new AppConfiguration(directory.Path, DevicePlatform.Desktop));

    private static SessionState Session(CrestApp app) => app.StoredSession!.Current;

    /// Puts a session file an installed release wrote in `directory`.
    private static void InstalledFile(StorageDirectory directory) =>
        File.Copy(Path.Combine(AppContext.BaseDirectory, "Storage", "Fixtures", "installed-session.sqlite"), directory.File);

    /// Changes the session file as a version from before the library does when
    /// the person makes `edit` there, with the journal it stages.
    private static void Older(StorageDirectory directory, Func<SessionState, SessionState> edit) {
        using var file = SqliteConnection.Open(directory.File, Sqlite.OpenReadWrite);
        var held = StoredSession.Decode(file.Parts().ToDictionary(part => part, part => file.Read(part)!, StringComparer.Ordinal));
        var edited = edit(held.Session!);
        var journal = held.Journal!.Stage(edited, SyncDeletionReason.ExplicitDelete, StoredSessionCodec.Seconds(DateTimeOffset.UtcNow));
        var checkpoint = new NativeSessionCheckpoint(edited);
        file.InTransaction(() => {
            file.Write(StoragePart.Core.Name, checkpoint.Core());
            foreach (var space in edited.Spaces) file.Write(StoragePart.History(space.Id).Name, checkpoint.History(space.Id));
            file.Write(StoragePart.Journal.Name, journal.Read());
        });
    }

    #endregion
}
