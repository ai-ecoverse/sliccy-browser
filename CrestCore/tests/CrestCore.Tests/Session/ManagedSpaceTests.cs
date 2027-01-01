using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// The Space of the account the device's management enrolled: it stays on the
/// device and apart from every other Space.
public sealed class ManagedSpaceTests {
    private const string WorkAddress = "https://intranet.work.example/";

    [Fact]
    public void TheManagedSpaceIsTheOnlyOneAndStaysApartFromEveryOtherSpace() {
        using var directory = new StorageDirectory();
        var document = SavedSession().Document["session"]!.AsObject();
        document.Remove("disposableSeedMarker");
        var (first, work) = (SpaceId(document["spaces"]![0]!), Guid.NewGuid());
        using var app = new CrestApp(new AppConfiguration(directory.Path, DevicePlatform.Desktop));
        var answered = app.Send(Adoption(document));
        var (workspace, opened) = TestWorkspaces.OpenStored(app);
        _ = DrainLaunch(app, [.. answered, .. opened]);

        app.Send(new CreateManagedSpace(workspace, work));
        Assert.IsType<ManagedSpaceExists>(Assert.Throws<Rejected>(() => app.Send(new CreateManagedSpace(workspace, Guid.NewGuid()))).Rejection);
        var space = app.Workspace(workspace).Current.KnownSpace(work);
        Assert.Equal(("Work", true, false), (space.Settings.Name, space.IsManaged, space.Settings.CredentialPreferences.IsEnabled));
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, work, tab, new TabContent(WorkAddress, null, "Intranet"), TabPlacement.Current, null, false, TabOpening.Beside));

        // Nothing moves into the work Space or out of it, and it joins no group.
        Assert.IsType<ManagedSpaceKeepsApart>(Assert.Throws<Rejected>(() =>
            app.Send(new MoveTabToSpace(workspace, window, work, tab, first, null, null, null))).Rejection);
        var personal = app.Workspace(workspace).Current.KnownSpace(first).Tabs[0].Id;
        Assert.IsType<ManagedSpaceKeepsApart>(Assert.Throws<Rejected>(() =>
            app.Send(new MoveTabToSpace(workspace, window, first, personal, work, null, null, null))).Rejection);
        Assert.IsType<ManagedSpaceKeepsApart>(Assert.Throws<Rejected>(() => app.Send(new JoinSpace(workspace, work, first))).Rejection);
        Assert.IsType<ManagedSpaceKeepsApart>(Assert.Throws<Rejected>(() => app.Send(new JoinSpace(workspace, first, work))).Rejection);

        // It saves no passwords, which would sync, and never stands in for the last Space of the person's own.
        Assert.IsType<ManagedSpaceKeepsApart>(Assert.Throws<Rejected>(() => app.Send(new SetCredentialPreferences(workspace, work,
            new CredentialPreferences(IsEnabled: true, SyncsCrestPasswordsWithICloud: false, AlsoOffersSaveToSystemPasswords: false, NeverSavedSites: [])))).Rejection);
        Assert.IsType<CannotDeleteLastSpace>(Assert.Throws<Rejected>(() =>
            app.Send(new BeginDeletingSpace(workspace, window, first, Guid.NewGuid()))).Rejection);

        // An edit of another Space stages, and the journal never learns of the work Space, not even that something of it went.
        app.Send(Renaming(workspace, document, "Staged"));
        app.Send(new CloseTab(workspace, window, work, tab));
        app.Send(new ClearHistory(workspace, work, BrowsingDataRange.AllTime));
        app.StoredSync!.Flush();
        var journal = Encoding.UTF8.GetString(app.StoredSync.Snapshot.Read());
        Assert.Contains("Staged", journal, StringComparison.Ordinal);
        Assert.DoesNotContain(work.ToString("D"), journal, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain(tab.ToString("D"), journal, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain(WorkAddress, journal, StringComparison.Ordinal);
    }

    [Fact]
    public void SharedRecordsNeverHoldTheManagedSpaceAndLeaveItWhereTheDeviceKeepsIt() {
        var (personal, work, other) = (Fixed(3_000), Fixed(3_001), Fixed(3_002));
        var managed = SpaceOf(work, Fixed(3_091), "Work", tabs: [TabOf(Fixed(3_011), url: WorkAddress)]);
        managed["managed"] = true;
        var local = SessionOf(SpaceOf(personal, Fixed(3_090), "Personal", tabs: [TabOf(Fixed(3_010))]), managed,
            SpaceOf(other, Fixed(3_092), "Other", tabs: [TabOf(Fixed(3_012))]));
        var journal = new JournalUnderTest(Fixed(3_099));
        journal.Stage(local, at: 300);

        Assert.Equal([personal, other], journal.Values(SyncRecordKind.Space).Select(value => StoredSessionCodec.Identity(value["id"])).Order());
        Assert.DoesNotContain(WorkAddress, Encoding.UTF8.GetString(journal.Journal.Read()), StringComparison.Ordinal);
        var materialized = journal.Materialize(local);
        Assert.Equal([personal, work, other], Ids(materialized["spaces"]));
        Assert.True(materialized["spaces"]![1]!["managed"]!.GetValue<bool>());
        Assert.Equal(WorkAddress, materialized["spaces"]![1]!["tabs"]![0]!["url"]!.GetValue<string>());
    }
    /// Shortcuts, a Focus and agents know only the person's own Spaces, an
    /// export writes only those, and nothing else of the app hands its pages,
    /// or the addresses it saw, to another Space.
    [Fact]
    public void NothingThatReadsTheSessionForAnotherPlaceReachesTheManagedSpace() {
        using var directory = new StorageDirectory();
        var (app, workspace, spaces) = DeviceApp(directory, platform: DevicePlatform.Mobile);
        using var disposal = app;
        var (first, work, window) = (SpaceId(spaces[0]!), Guid.NewGuid(), Guid.NewGuid());
        app.Send(new CreateManagedSpace(workspace, work));
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: true), new RecordingEngine().Run);
        app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], RestoresTabs: true));
        app.Send(new ShowSpace(window, work));
        var (tab, page) = LiveTab(app, engine, workspace, window, work, WorkAddress);
        Browse(app, engine, page, WorkAddress, "Intranet");

        Assert.DoesNotContain(app.Query(new AutomationSpaces()).Spaces, space => space.SpaceId == work);
        Assert.NotEmpty(app.Query(new AutomationTabs()).Tabs);
        Assert.DoesNotContain(app.Query(new AutomationTabs()).Tabs, listed => listed.SpaceId == work);
        Assert.IsType<AutomationTabUnavailable>(Assert.Throws<Rejected>(() => app.Send(new HoldAutomationTab(tab, Held: true))).Rejection);
        Assert.False(app.Device.OffersToAgents(work));
        Assert.True(app.Device.OffersToAgents(first));

        foreach (var format in ExportFormat.All)
            Assert.DoesNotContain(WorkAddress, Encoding.UTF8.GetString(app.Query(new ExportWorkspace(workspace, format)).Contents), StringComparison.Ordinal);

        Assert.IsType<ManagedSpaceKeepsApart>(Assert.Single(app.Query(
            new CommandReadings(ContextFor(window, page), BrowserCommand.OpenPageInPrivateWindow))).Obstacle);

        // A page of a window over the Space is never one the next launch loads by itself.
        Assert.DoesNotContain(app.Device.Records().LoadedTabs, loaded => loaded.SpaceId == work);
        // A Peek's page stays where it was opened, either way.
        foreach (var (from, to) in new[] { (work, first), (first, work) }) {
            var peek = Guid.NewGuid();
            app.Send(new OpenPage(peek, workspace, from, null, window, TransientPresentation.Peek));
            app.Report(engine, new PageCreated(peek));
            Assert.IsType<ManagedSpaceKeepsApart>(Assert.Throws<Rejected>(() =>
                app.Send(new PromoteTransientPage(workspace, window, peek, to, TabPlacement.Current, Shows: true))).Rejection);
        }
        // A link's menu offers the page's own Space alone, from there and from anywhere else.
        var link = app.Query(new PageContentMenu(window, page, "https://elsewhere.example/", null, IsMainFrame: true)).Leading;
        Assert.IsType<PageContentMenuChoice>(Assert.IsType<MenuActionRow>(Assert.Single(link)).Choice);
        app.Send(new ShowSpace(window, first));
        var (_, own) = LiveTab(app, engine, workspace, window, first, "https://own.example/");
        app.Report(engine, new PageStateChanged(own, Showing("https://own.example/")));
        Assert.DoesNotContain(app.Query(new PageContentMenu(window, own, "https://elsewhere.example/", null, IsMainFrame: true)).Leading
            .OfType<MenuSubmenuRow>().SelectMany(row => row.Items).OfType<MenuActionRow>(), row => row.Choice is PageLinkToSpaceChoice choice && choice.SpaceId == work);
        app.Send(new RememberQuickWindowSpace(WorkAddress, work));
        Assert.Empty(app.Device.Links.RememberedSites);
    }

    /// The cloud's copy taking the place of this device's Spaces, even an
    /// empty one, leaves the managed Space and a Space of the person's own.
    [Fact]
    public void ReplacingEverythingWithTheCloudsCopyLeavesTheManagedSpaceBesideOneOfTheirOwn() {
        var (personal, work) = (Fixed(3_100), Fixed(3_101));
        var managed = SpaceOf(work, Fixed(3_191), "Work", tabs: [TabOf(Fixed(3_111), url: WorkAddress)]);
        managed["managed"] = true;
        var local = TestWorkspaces.Seed(SessionOf(SpaceOf(personal, Fixed(3_190), "Personal", tabs: [TabOf(Fixed(3_110))]), managed));
        var emptySpace = NewSpace();

        var replaced = NativeSyncSessionTransition.Prepare(NativeSyncJournal.Fresh(Fixed(3_199)), local, [], replacing: true, DateTimeOffset.UtcNow,
            emptySpace, access: null, new TestIds()).Session;

        Assert.Equal(WorkAddress, replaced.KnownSpace(work).Tabs[0].Url);
        Assert.Equal((2, false), (replaced.Spaces.Count, replaced.Spaces.Any(space => space.Id == personal)));
        Assert.NotEqual(work, replaced.DefaultSpaceId);
    }
}
