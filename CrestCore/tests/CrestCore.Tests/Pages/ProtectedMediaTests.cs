using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// The protected media fallback: a page whose engine cannot play the key
/// system it asked for stays, signed in, and offers an engine that plays
/// protected media through the platform once for each site it shows, unless
/// the person chose an engine for the site.
public sealed class ProtectedMediaTests {
    /// A live page of the fixture tab on a default Chromium binding, with a
    /// WebKit binding beside it that plays protected media when `webKitPlays`.
    private static (CrestApp App, Engine Chromium, RecordingEngine ChromiumBinding, Engine WebKit, RecordingEngine WebKitBinding,
        Guid Page, Guid Workspace, Guid Window, Guid Space, Guid Tab) ChromiumPage(bool webKitPlays = true) {
        var fixture = SavedSession();
        var app = new CrestApp();
        var (chromiumBinding, webKitBinding) = (new RecordingEngine(), new RecordingEngine());
        var chromium = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.Required, IsDefault: true),
            chromiumBinding.Run);
        var webKit = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit,
            webKitPlays ? [.. EngineCapability.Required, EngineCapability.ProtectedMedia] : EngineCapability.Required, IsDefault: false),
            webKitBinding.Run);
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, fixture.Space, fixture.Tab, window));
        app.Report(chromium, new PageCreated(page));
        app.Report(chromium, new NavigationCommitted(page, TabUrl(app, workspace, fixture.Space, fixture.Tab), SameDocument: false));
        app.Drain();
        return (app, chromium, chromiumBinding, webKit, webKitBinding, page, workspace, window, fixture.Space, fixture.Tab);
    }

    private static string TabUrl(CrestApp app, Guid workspace, Guid space, Guid tab) =>
        app.Workspace(workspace).Current.Spaces.Single(held => held.Id == space).Tabs.Single(held => held.Id == tab).Url!;

    [Fact]
    public void APageStaysAndOffersAnEngineThatPlaysProtectedMediaOnceForEachSite() {
        var (app, chromium, chromiumBinding, _, webKitBinding, page, workspace, window, space, tab) = ChromiumPage();
        using var disposal = app;
        var url = TabUrl(app, workspace, space, tab);
        var site = new WebAddress(url).Origin!;
        const string other = "https://video.example.com/watch";
        void Show(string address) {
            app.Report(chromium, new NavigationCommitted(page, address, SameDocument: false));
            app.Drain();
        }
        IReadOnlyList<Change> Ask() {
            app.Report(chromium, new ProtectedMediaUnavailable(page, KeySystem.Widevine));
            return [.. app.Drain()];
        }
        int sent = chromiumBinding.Commands.Count;

        Assert.Equal(new ProtectedMediaOffered(page, space, window, site, EngineKind.WebKit), Assert.Single(Ask()));
        Assert.Equal(sent, chromiumBinding.Commands.Count);
        Assert.Empty(webKitBinding.Commands);
        Assert.Null(app.Device.ChosenEngine(space, site));

        // The same site never repeats the offer, in this document or the next; another site makes its own.
        Assert.Empty(Ask());
        Show(url);
        Assert.Empty(Ask());
        Show(other);
        Assert.Equal(new WebAddress(other).Origin, Assert.IsType<ProtectedMediaOffered>(Assert.Single(Ask())).Origin);

        // A site the person chose an engine for offers nothing.
        const string chosen = "https://chosen.example.com/watch";
        app.Send(new ChooseSiteEngine(space, new WebAddress(chosen).Origin!, EngineKind.Chromium));
        Show(chosen);
        Assert.Empty(Ask());
    }

    [Fact]
    public void AVideoServiceThatRefusesChromiumsWidevineOpensWhereProtectedMediaPlaysUnlessThePersonChoseAnEngine() {
        var (app, chromium, chromiumBinding, webKit, webKitBinding, _, workspace, window, space, _) = ChromiumPage();
        using var disposal = app;
        const string netflix = "https://www.netflix.com/browse";

        var (_, service) = LiveTab(app, webKit, workspace, window, space, netflix);
        Assert.Equal(EngineKind.WebKit, CreatedOn(service, chromiumBinding, webKitBinding));

        app.Send(new ChooseSiteEngine(space, new WebAddress(netflix).Origin!, EngineKind.Chromium));
        var (_, chosen) = LiveTab(app, chromium, workspace, window, space, netflix);
        Assert.Equal(EngineKind.Chromium, CreatedOn(chosen, chromiumBinding, webKitBinding));
    }

    [Fact]
    public void AShownPageWithoutAnEngineForProtectedMediaReportsUnplayableOncePerDocument() {
        var (app, chromium, _, _, _, page, workspace, _, space, tab) = ChromiumPage(webKitPlays: false);
        using var disposal = app;
        var url = TabUrl(app, workspace, space, tab);

        app.Report(chromium, new ProtectedMediaUnavailable(page, KeySystem.Widevine));
        Assert.Equal(new ProtectedMediaUnplayable(page, KeySystem.Widevine),
            Assert.Single(app.Drain().OfType<ProtectedMediaUnplayable>()));

        // A second report for the same document yields nothing.
        app.Report(chromium, new ProtectedMediaUnavailable(page, KeySystem.Widevine));
        Assert.Empty(app.Drain().OfType<ProtectedMediaUnplayable>());

        // A new committed document can yield it again.
        app.Report(chromium, new NavigationCommitted(page, "https://video.example.com/watch", SameDocument: false));
        app.Drain();
        app.Report(chromium, new ProtectedMediaUnavailable(page, KeySystem.PlayReady));
        Assert.Equal(new ProtectedMediaUnplayable(page, KeySystem.PlayReady),
            Assert.Single(app.Drain().OfType<ProtectedMediaUnplayable>()));

        // An explicit site engine choice suppresses the change.
        app.Send(new ChooseSiteEngine(space, new WebAddress(url).Origin!, EngineKind.Chromium));
        app.Report(chromium, new NavigationCommitted(page, url, SameDocument: false));
        app.Drain();
        app.Report(chromium, new ProtectedMediaUnavailable(page, KeySystem.Widevine));
        Assert.Empty(app.Drain().OfType<ProtectedMediaUnplayable>());
    }
}
