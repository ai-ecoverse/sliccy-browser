using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// The folder the managed account's Space is kept in: everything of the Space
/// lies there and nowhere else, one that can't be read keeps nothing else from
/// opening and stays untouched, and a wipe that began always finishes.
public sealed class ManagedSpaceStorageTests : IDisposable {
    #region Static Variables

    private const string WorkHost = "intranet.work.example";
    private const string WorkAddress = "https://intranet.work.example/plan";

    #endregion

    #region Variables

    private readonly StorageDirectory directory = new();
    private readonly Guid work = Guid.NewGuid(), window = Guid.NewGuid();
    private string Folder => Path.Combine(directory.Path, ManagedSpaceStore.DirectoryName);
    private string Record => Path.Combine(directory.Path, ManagedSpaceRecord.DirectoryName, ManagedSpaceRecord.FileName);
    private string WorkSpaces => Path.Combine(Folder, Library.DirectoryName, LibraryFile.Spaces.FileName);

    #endregion

    #region Actions - Fixtures

    public void Dispose() {
        Allow(Folder);
        directory.Dispose();
    }

    /// One run of an app under device management over `root`, which has a
    /// session of its own from the first run on.
    private static (CrestApp App, Guid Workspace) Run(string root) {
        var app = new CrestApp(new AppConfiguration(root, DevicePlatform.Mobile));
        if (app.StoredSync is null) {
            var document = SavedSession().Document["session"]!.AsObject();
            document.Remove("disposableSeedMarker");
            app.Send(Adoption(document));
        }
        return (app, TestWorkspaces.OpenStored(app).Workspace);
    }

    /// The managed Space, browsed: a page with a visit, a closed tab, a site
    /// permission, a zoom, a site without blocking and something typed.
    private void Browse(CrestApp app, Guid workspace) {
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: true), new RecordingEngine().Run);
        app.Send(new OpenWindow(window, workspace, Saved: true, null, work, [], RestoresTabs: true));
        app.Send(new ShowSpace(window, work));
        foreach (string address in new[] { WorkAddress, WorkAddress + "/closed" }) {
            var (tab, page) = LiveTab(app, engine, workspace, window, work, address);
            PageFixtures.Browse(app, engine, page, address, "Plan of " + WorkHost);
            app.Send(new SetSiteZoom(page, address, 1.5));
            if (address != WorkAddress) app.Send(new CloseTab(workspace, window, work, tab));
        }
        var origin = new SiteOrigin("https", WorkHost, 443);
        app.Send(new DecideSitePermission(work, origin, SitePermission.Camera, null, SitePermissionDecision.GrantPersistently));
        app.Send(new SetSiteContentBlocking(work, origin, Blocks: false));
    }

    private static SpaceState Space(CrestApp app, Guid workspace, Guid space) => app.Workspace(workspace).Current.KnownSpace(space);

    private static void Settle(CrestApp app) => _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);

    /// Everything the managed Space's folder and record hold, by path.
    private Dictionary<string, string> Kept() => Directory.GetFiles(Folder, "*", SearchOption.AllDirectories).Append(Record)
        .ToDictionary(file => Path.GetRelativePath(directory.Path, file), file => Convert.ToHexString(File.ReadAllBytes(file)));

    /// Has the system refuse to read what is at `path`, a folder or a file, as
    /// it does for protected files while a device is locked.
    private static void Refuse(string path) {
        if (!OperatingSystem.IsWindows()) File.SetUnixFileMode(path, UnixFileMode.None);
    }

    private static void Allow(string path) {
        if (!OperatingSystem.IsWindows() && Path.Exists(path))
            File.SetUnixFileMode(path, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
    }

    private static Rejection Refusal(Action action) => Assert.Throws<Rejected>(action).Rejection;

    #endregion

    #region Actions - Apart

    [Fact]
    public void EverythingOfTheManagedSpaceLiesInItsFolderAndComesBackFromThere() {
        SpaceState before;
        var (app, workspace) = Run(directory.Path);
        using (app) {
            app.Send(new OpenManagedSpace(workspace, AccountIsManaged: true));
            app.Send(new CreateManagedSpace(workspace, work));
            // It is on disk by the time it is made.
            Assert.True(File.Exists(WorkSpaces));
            Browse(app, workspace);
            Settle(app);
            before = Space(app, workspace, work);
            Assert.Equal((1, 2), (before.ArchivedTabs.Count, before.History.Count));
        }

        // Neither the library, its last good copies and the copy older versions open, nor the record, know where it has been.
        foreach (string file in Directory.GetFiles(directory.Path, "*", SearchOption.AllDirectories))
            Assert.Equal(file.StartsWith(Folder + Path.DirectorySeparatorChar, StringComparison.Ordinal) && file.EndsWith(".sqlite", StringComparison.Ordinal)
                && !file.Contains("recovery", StringComparison.Ordinal), File.ReadAllBytes(file).AsSpan().IndexOf(Encoding.UTF8.GetBytes(WorkHost)) >= 0);

        // The record holds two random identities and nothing else.
        var record = JsonNode.Parse(File.ReadAllText(Record))!.AsObject();
        Assert.Equal([("profile", before.OwnProfileId), ("space", work)], record.Select(member => (member.Key, member.Value!.GetValue<Guid>())).Order());

        // A build without device management opens without it, and doesn't look for it. Neither does one whose account is no longer managed.
        var kept = Kept();
        var (unmanaged, plain) = Run(directory.Path);
        using (unmanaged) {
            unmanaged.Send(new OpenManagedSpace(plain, AccountIsManaged: false));
            Assert.DoesNotContain(unmanaged.Workspace(plain).Current.Spaces, space => space.IsManaged);
            unmanaged.Send(new OpenWindow(window, plain, Saved: true, null, null, [], RestoresTabs: true));
            Assert.NotEqual(work, unmanaged.Device.OpenWindow(window)!.ShownSpaceId);
        }
        Assert.Equal(kept, Kept());

        var (again, reopened) = Run(directory.Path);
        using (again) {
            again.Send(new OpenManagedSpace(reopened, AccountIsManaged: true));
            Assert.Equal(before, Space(again, reopened, work));
            Assert.Equal(work, again.Workspace(reopened).Current.Spaces[^1].Id);
            var origin = new SiteOrigin("https", WorkHost, 443);
            Assert.Equal(SitePermissionDecision.GrantPersistently, again.Device.Decision(work, origin, SitePermission.Camera));
            Assert.Contains(again.Device.BlockingSites, site => site.Origin == origin);
            Assert.Contains(again.Device.Records().SiteZoom, choice => choice.Host == WorkHost);
            Assert.IsType<ManagedSpaceExists>(Refusal(() => again.Send(new CreateManagedSpace(reopened, Guid.NewGuid()))));
        }
    }

    [Fact]
    public void ADeviceThatNeverHadAManagedSpaceKeepsNothingOfOne() {
        var (app, workspace) = Run(directory.Path);
        using (app) {
            app.Send(new OpenManagedSpace(workspace, AccountIsManaged: true));
            app.Send(new EraseManagedSpace(workspace));
            Settle(app);
        }
        Assert.DoesNotContain(Directory.GetFileSystemEntries(directory.Path), entry => Path.GetFileName(entry).StartsWith("ManagedSpace", StringComparison.Ordinal));
        using var core = SqliteConnection.OpenStored(directory.InLibrary(LibraryFile.Spaces));
        Assert.DoesNotContain(core.ReadEntries(), entry => entry.Data is { } data && Encoding.UTF8.GetString(data).Contains("managed", StringComparison.Ordinal));
    }

    /// What the person removes from the Space leaves its library's logs too,
    /// as it does the shared library's.
    [Fact]
    public void WhatThePersonRemovesLeavesTheManagedSpacesLogs() {
        const string removed = "https://intranet.work.example/removed";
        var (app, workspace) = Run(directory.Path);
        using var disposal = app;
        app.Send(new CreateManagedSpace(workspace, work));
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: true), new RecordingEngine().Run);
        app.Send(new OpenWindow(window, workspace, Saved: true, null, work, [], RestoresTabs: true));
        app.Send(new ShowSpace(window, work));
        var (_, page) = LiveTab(app, engine, workspace, window, work, removed);
        PageFixtures.Browse(app, engine, page, removed, "Removed");
        PageFixtures.Browse(app, engine, page, WorkAddress, "Plan");
        Settle(app);
        Assert.True(Holds());
        // A launch empties the logs once by itself, after ten seconds.
        Thread.Sleep(TimeSpan.FromSeconds(11));
        app.Send(new RemoveHistoryAddress(workspace, work, removed));

        Assert.True(SpinWait.SpinUntil(() => !Holds(), TimeSpan.FromSeconds(30)));

        bool Holds() => Directory.GetFiles(Path.Combine(Folder, Library.DirectoryName)).Where(file => !file.EndsWith("-shm", StringComparison.Ordinal)).Any(path => {
            using var stored = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            using var bytes = new MemoryStream();
            stored.CopyTo(bytes);
            return bytes.ToArray().AsSpan().IndexOf(Encoding.UTF8.GetBytes(removed)) >= 0;
        });
    }

    #endregion

    #region Actions - Crashes

    /// A save writes the shared library, then the managed Space's. What a
    /// crash between the two leaves opens, each side whole, with the managed
    /// Space as its last save had it.
    [Fact]
    public void ACrashInTheMiddleOfASaveLeavesTheManagedSpaceOneSaveBehindAndEverythingWhole() {
        using var crashed = new StorageDirectory();
        var (app, workspace) = Run(directory.Path);
        var own = app.Workspace(workspace).Current.Spaces[0];
        using (app) {
            app.Send(new CreateManagedSpace(workspace, work));
            var tab = Guid.NewGuid();
            app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], RestoresTabs: true));
            app.Send(new OpenTab(workspace, window, work, tab, new TabContent(WorkAddress, null, "Plan"), TabPlacement.Current, null, true, TabOpening.Beside));
            Settle(app);
            RefuseWrites(Folder, "core");
            app.Send(new RenameTab(workspace, work, tab, "Never saved"));
            app.Send(new RenameTab(workspace, own.Id, own.Tabs[0].Id, "Saved"));
            _ = DrainUntil(app, changes => changes.OfType<StorageFailed>().Any());
            // The save is still owed, and one the cloud's transport waits for goes through all the same.
            app.StoredSync!.Flush();
            Assert.NotNull(app.Query(new PendingSave()).Revision);
            Assert.Contains("Saved", Encoding.UTF8.GetString(StoredParts(directory)["journal"]), StringComparison.Ordinal);
            CopyFolder(directory.Path, crashed.Path);
            AcceptWrites(Folder);
            Settle(app);
        }

        foreach (var (root, title) in new[] { (crashed.Path, (string?)null), (directory.Path, "Never saved") }) {
            if (title is null) AcceptWrites(Path.Combine(root, ManagedSpaceStore.DirectoryName));
            var (relaunched, reopened) = Run(root);
            using var disposal = relaunched;
            relaunched.Send(new OpenManagedSpace(reopened, AccountIsManaged: true));
            Assert.Equal("Saved", Space(relaunched, reopened, own.Id).Tabs[0].CustomTitle);
            var plan = Assert.Single(Space(relaunched, reopened, work).Tabs, tab => tab.Url == WorkAddress);
            Assert.Equal(title, plan.CustomTitle);
        }
    }

    [Fact]
    public void ADamagedSpacesFileGivesWayToItsLastGoodCopyOrToAnEmptySpaceAndTheOthersOpen() {
        foreach (bool copied in new[] { true, false }) {
            using var damaged = new StorageDirectory();
            string folder = Path.Combine(damaged.Path, ManagedSpaceStore.DirectoryName);
            string spaces = Path.Combine(folder, Library.DirectoryName, LibraryFile.Spaces.FileName);
            Guid profile;
            var (app, workspace) = Run(damaged.Path);
            using (app) {
                app.Send(new CreateManagedSpace(workspace, work));
                profile = Space(app, workspace, work).OwnProfileId;
                app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], RestoresTabs: true));
                app.Send(new OpenTab(workspace, window, work, Guid.NewGuid(), new TabContent(WorkAddress, null, "Plan"), TabPlacement.Current, null, true, TabOpening.Beside));
            }
            // The launch that reads it whole keeps the copy.
            if (copied) {
                (app, workspace) = Run(damaged.Path);
                using (app) app.Send(new OpenManagedSpace(workspace, AccountIsManaged: true));
            }
            byte[] bytes = File.ReadAllBytes(spaces);
            bytes.AsSpan(100).Fill(0xAA);
            File.WriteAllBytes(spaces, bytes);

            var (again, reopened) = Run(damaged.Path);
            using (again) {
                again.Send(new OpenManagedSpace(reopened, AccountIsManaged: true));
                var space = Space(again, reopened, work);
                Assert.Equal((profile, copied), (space.OwnProfileId, space.Tabs.Any(tab => tab.Url == WorkAddress)));
            }
            Assert.Single(Directory.GetDirectories(folder, "Recovery-*"));
        }
    }

    #endregion

    #region Actions - What can't be read now

    /// The folder can't be read, as while the device is locked, or its files
    /// hold what their protection makes of them. Either way the other Spaces
    /// open and save, nothing in the folder changes, no new Space takes its
    /// place, and the Space comes back once it can be read.
    [Fact]
    public void AManagedSpaceThatCannotBeReadNowKeepsNothingElseFromOpeningAndStaysUntouched() {
        SpaceState before;
        var (app, workspace) = Run(directory.Path);
        using (app) {
            app.Send(new CreateManagedSpace(workspace, work));
            Browse(app, workspace);
            before = Space(app, workspace, work);
        }
        string library = Path.Combine(Folder, Library.DirectoryName);
        byte[] readable = File.ReadAllBytes(WorkSpaces);
        (string What, Action Refuses, Action Allows)[] states = [
            ("the folder", () => Refuse(Folder), () => Allow(Folder)),
            ("the library", () => Refuse(library), () => Allow(library)),
            ("a file", () => Refuse(WorkSpaces), () => Allow(WorkSpaces)),
            ("its bytes", () => File.WriteAllBytes(WorkSpaces, [.. readable.Select(value => (byte)(value ^ 0x5C))]), () => File.WriteAllBytes(WorkSpaces, readable))
        ];
        foreach (var (what, refuses, allows) in states) {
            if (OperatingSystem.IsWindows() && what != "its bytes") continue;
            refuses();
            allows();
            var kept = Kept();
            refuses();

            var (launched, opened) = Run(directory.Path);
            using (launched) {
                Assert.IsType<ManagedSpaceUnreadable>(Refusal(() => launched.Send(new OpenManagedSpace(opened, AccountIsManaged: true))));
                Assert.IsType<ManagedSpaceUnreadable>(Refusal(() => launched.Send(new CreateManagedSpace(opened, Guid.NewGuid()))));
                var session = launched.Workspace(opened).Current;
                Assert.DoesNotContain(session.Spaces, space => space.IsManaged);
                launched.Send(new RenameTab(opened, session.Spaces[0].Id, session.Spaces[0].Tabs[0].Id, what));
                Settle(launched);

                allows();
                Assert.True(kept.OrderBy(file => file.Key).SequenceEqual(Kept().OrderBy(file => file.Key)), what);
                launched.Send(new OpenManagedSpace(opened, AccountIsManaged: true));
                Assert.Equal(before, Space(launched, opened, work));
                Assert.Equal(what, Space(launched, opened, session.Spaces[0].Id).Tabs[0].CustomTitle);
            }
        }
    }

    #endregion

    #region Actions - Wipes

    /// Wherever a wipe stops, its folder is gone or goes first at the next
    /// launch, nothing of the Space opens again, and it ends once the platform
    /// erased the profile.
    [Fact]
    public void AnInterruptedWipeFinishesAtTheNextLaunchBeforeAnythingOfTheSpaceOpens() {
        using var began = new StorageDirectory();
        using var noted = new StorageDirectory();
        Guid profile;
        var (app, workspace) = Run(directory.Path);
        using (app) {
            app.Send(new CreateManagedSpace(workspace, work));
            Browse(app, workspace);
            Settle(app);
            // The process may stop once the record says so, before the folder went.
            CopyFolder(directory.Path, noted.Path);
            profile = Space(app, workspace, work).OwnProfileId;
            app.Send(new BeginDeletingSpace(workspace, window, work, Guid.NewGuid()));
            Assert.False(Directory.Exists(Folder));
            CopyFolder(directory.Path, began.Path);
        }
        new ManagedSpaceRecord(work, profile, Guid.NewGuid()).Write(noted.Path);

        foreach (string root in new[] { began.Path, noted.Path }) {
            var (relaunched, reopened) = Run(root);
            using var disposal = relaunched;
            // By then the account may be gone from the device's management.
            relaunched.Send(new OpenManagedSpace(reopened, AccountIsManaged: false));
            Assert.False(Directory.Exists(Path.Combine(root, ManagedSpaceStore.DirectoryName)));
            var session = relaunched.Workspace(reopened).Current;
            var deletion = Assert.Single(session.SpaceDeletions);
            Assert.Equal((work, true), (deletion.SpaceId, deletion.Erasing.SequenceEqual([profile])));
            Assert.All(session.KnownSpace(work).Tabs, tab => Assert.Null(tab.Url));
            Assert.Empty(session.KnownSpace(work).History);
            relaunched.Send(new OpenWindow(window, reopened, Saved: true, null, null, [], RestoresTabs: true));
            Assert.NotEqual(work, relaunched.Device.OpenWindow(window)!.ShownSpaceId);
            // No new Space comes before the old one is gone, which it isn't until its profile is erased.
            Assert.IsType<ManagedSpaceExists>(Refusal(() => relaunched.Send(new CreateManagedSpace(reopened, Guid.NewGuid()))));
            var finishing = new FinishDeletingSpace(reopened, window, work, deletion.Id);
            Assert.IsType<SpaceDataNotErased>(Refusal(() => relaunched.Send(finishing)));
            // What the platform wrote there meanwhile goes too.
            Directory.CreateDirectory(Path.Combine(root, ManagedSpaceStore.DirectoryName, "Downloads"));
            relaunched.Send(new DeleteProfileData(Guid.NewGuid(), profile, Ephemeral: false));
            // When the library can't take it, the Space waits to be finished again and never gets a folder back.
            RefuseWrites(root, "core");
            relaunched.Send(new RenameTab(reopened, session.Spaces[0].Id, session.Spaces[0].Tabs[0].Id, "Renamed meanwhile"));
            Assert.IsType<SaveFailed>(Refusal(() => relaunched.Send(finishing)));
            AcceptWrites(root);
            Settle(relaunched);
            relaunched.Send(finishing);
            Assert.DoesNotContain(Directory.GetFileSystemEntries(root), entry => Path.GetFileName(entry).StartsWith("ManagedSpace", StringComparison.Ordinal));
            // The cloud never hears of it, neither while it was there nor that it went.
            relaunched.StoredSync!.Flush();
            Settle(relaunched);
            using (var core = SqliteConnection.OpenStored(Path.Combine(root, Library.DirectoryName, LibraryFile.Spaces.FileName)))
                Assert.DoesNotContain(core.ReadEntries(), entry => (entry.Key + entry.Space).Contains(work.ToString("D"), StringComparison.OrdinalIgnoreCase));

            relaunched.Send(new CreateManagedSpace(reopened, Guid.NewGuid()));
        }
    }

    /// An organization's wipe reaches a Space nobody can read now, and one
    /// whose folder something else removed: its management, for one.
    [Fact]
    public void AWipeNeedsNothingItCanReadAndAFolderThatIsGoneCountsAsOne() {
        foreach (bool gone in new[] { false, true }) {
            using var root = new StorageDirectory();
            string folder = Path.Combine(root.Path, ManagedSpaceStore.DirectoryName);
            Guid profile;
            var (app, workspace) = Run(root.Path);
            using (app) {
                app.Send(new CreateManagedSpace(workspace, work));
                app.Send(new OpenWindow(window, workspace, Saved: true, null, work, [], RestoresTabs: true));
                app.Send(new ShowSpace(window, work));
                profile = Space(app, workspace, work).OwnProfileId;
            }
            if (gone) Directory.Delete(folder, recursive: true);
            else File.WriteAllText(Path.Combine(folder, Library.DirectoryName, LibraryFile.Spaces.FileName), "protected");

            var (relaunched, reopened) = Run(root.Path);
            using (relaunched) {
                // The windows and tabs the shared library still names are nothing to it.
                relaunched.Send(new OpenWindow(window, reopened, Saved: true, null, null, [], RestoresTabs: true));
                Assert.NotEqual(work, relaunched.Device.OpenWindow(window)!.ShownSpaceId);
                if (gone) relaunched.Send(new OpenManagedSpace(reopened, AccountIsManaged: true));
                else {
                    Assert.IsType<ManagedSpaceUnreadable>(Refusal(() => relaunched.Send(new OpenManagedSpace(reopened, AccountIsManaged: true))));
                    relaunched.Send(new EraseManagedSpace(reopened));
                }
                Assert.False(Directory.Exists(folder));
                var deletion = Assert.Single(relaunched.Workspace(reopened).Current.SpaceDeletions);
                Assert.Equal([profile], deletion.Erasing);
                relaunched.Send(new DeleteProfileData(Guid.NewGuid(), profile, Ephemeral: false));
                relaunched.Send(new FinishDeletingSpace(reopened, window, work, deletion.Id));
                Assert.False(Directory.Exists(Path.Combine(root.Path, ManagedSpaceRecord.DirectoryName)));
            }
        }
    }

    #endregion
}
