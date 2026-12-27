using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.DownloadFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A read model that starts after the app hears what it missed: the engines
/// and the shortcuts they offer, the search catalog, the order of Site
/// Controls' extensions, where each Space's downloads go (which a desktop window reads for its Settings and for each
/// download, and which the core publishes only as they change), every page
/// open now (so a
/// window whose interface loads again shows the pages its engine still holds),
/// every download the core keeps, in its order, then the questions still
/// waiting on the person, each until it settles.
public sealed class CatchUpTests {
    [Fact]
    public void ALateReadModelCatchesUpOnWhatTheDeviceHoldsAndTheQuestionsStillWaiting() {
        var (app, engine, _, page, workspace, _, space, _) = LivePage();
        using var disposal = app;
        var profile = ProfileOf(app, workspace, space);
        var folder = new SpaceDownloadPreferences(space, AsksWhereToSave: true, new DownloadFolder("Reports", [1, 2, 3]));
        app.Send(new SetSpaceDownloads(folder));
        app.Send(new SetDefaultPageZoom(1.25));
        app.Send(new ArrangeSiteControlExtensions(["b", "a"]));

        // An engine report asks whether to keep a download it warned about.
        app.Report(engine, new EngineDownloadChanged(Transfer(profile, page, EngineDownloadState.AwaitingApproval,
            warning: EngineDownloadWarning.DangerousFile, token: "danger:file")));
        var asked = app.Drain();
        var record = asked.OfType<DownloadUpdated>().Last().Row.Download;
        var approval = asked.OfType<DownloadApprovalAsked>().Single();

        var caught = app.Query(new CatchUp()).Changes;
        Assert.Equal(engine.Kind, Assert.Single(Assert.IsType<EnginesChanged>(caught[0]).Roster.Engines).Kind);
        Assert.Contains(Assert.IsType<ShortcutsChanged>(caught[1]).Bindings,
            binding => binding.Command == BrowserCommand.NewTab && binding.Keys is not null);
        Assert.NotEmpty(Assert.IsType<SearchCatalogChanged>(caught[2]).Providers);
        Assert.Equal(1.25, Assert.IsType<PagePreferencesChanged>(caught[3]).Preferences.DefaultZoom);
        Assert.Equal(["b", "a"], Assert.IsType<SiteControlExtensionOrderChanged>(caught[4]).Order.ExtensionIds);
        Assert.Equal(folder, Assert.Single(Assert.IsType<DownloadPreferencesChanged>(caught[5]).Spaces));
        Assert.Equal(page, Assert.IsType<PageOpened>(caught[6]).Page.Id);
        var updated = Assert.IsType<DownloadUpdated>(caught[7]);
        Assert.Equal((record, 0), (updated.Row.Download, updated.Position));
        Assert.Equal(approval, Assert.Single(caught.Skip(8)));

        // Once the person answers, the question no longer waits; the download stays.
        app.Send(new AnswerDownloadApproval(approval.PromptId, Approved: false));
        caught = app.Query(new CatchUp()).Changes;
        Assert.DoesNotContain(caught, change => change is DownloadApprovalAsked);
        Assert.Equal(record.Id, Assert.IsType<DownloadUpdated>(Assert.Single(caught.Skip(7))).Row.Download.Id);
    }

    [Fact]
    public void ALateReadModelCatchesUpOnWindowsShowingTheSameTab() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var fixture = SavedSession();
        var workspace = Guid.NewGuid();
        app.Device.AttachPersistent(TestWorkspaces.Session(fixture.Document["session"]!), legacySelection: null, workspace);
        var first = Guid.NewGuid();
        var second = Guid.NewGuid();
        var shown = new ShownTab(fixture.Space, fixture.Tab);
        app.Send(new OpenWindow(first, workspace, Saved: true, null, fixture.Space, [shown], RestoresTabs: true));
        app.Send(new OpenWindow(second, workspace, Saved: true, null, fixture.Space, [shown], RestoresTabs: true));

        var windows = app.Query(new CatchUp()).Changes.OfType<WindowChanged>().Select(change => change.Window).ToArray();
        Assert.Equal(new[] { first, second }.Order(), windows.Select(window => window.Id).Order());
        Assert.All(windows, window => Assert.Contains(shown, window.ShownTabs));
    }
}
