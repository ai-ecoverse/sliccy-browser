using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Apps that host pages, and what a test does to the pages they host.
internal static class PageFixtures {
    #region Actions - Hosting

    /// A memory-only app hosting the pages of a workspace of `kind`, opened
    /// from `session`, on a default engine binding, with one window open over
    /// it, reading the time from `clock` when given.
    internal static (CrestApp App, Engine Engine, RecordingEngine Binding, Guid Workspace, Guid Window) PageHost(
        JsonNode session, WorkspaceKind? kind = null, DevicePlatform? platform = null, EngineKind? engineKind = null,
        IClock? clock = null) {
        var configuration = new AppConfiguration(null, platform ?? DevicePlatform.Desktop);
        var app = clock is null ? new CrestApp(configuration) : new CrestApp(configuration, clock, new SystemIdSource());
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(engineKind ?? EngineKind.WebKit, EngineCapability.Required, IsDefault: true),
            binding.Run);
        var workspace = TestWorkspaces.Open(app, session, kind);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        return (app, engine, binding, workspace, window);
    }

    /// A live page for the fixture tab of a saved session's first Space, on
    /// the default engine of `PageHost`, reading the time from `clock` when given.
    internal static (CrestApp App, Engine Engine, RecordingEngine Binding, Guid Page, Guid Workspace, Guid Window, Guid Space, Guid Tab)
        LivePage(IClock? clock = null) {
        var fixture = SavedSession();
        var session = fixture.Document["session"]!;
        var (app, engine, binding, workspace, window) = PageHost(session, clock: clock);
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, fixture.Space, fixture.Tab, window));
        app.Report(engine, new PageCreated(page));
        app.Drain();
        return (app, engine, binding, page, workspace, window, fixture.Space, fixture.Tab);
    }

    /// The page of `tab` in `window`: the one the core opened as the window
    /// showed it, or a new one.
    internal static Guid HostedPage(CrestApp app, Guid workspace, Guid space, Guid tab, Guid window) {
        if (app.Pages.PageForTab(workspace, window, tab) is { } shown) return shown.Id;
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, space, tab, window));
        return page;
    }

    /// A current tab showing `url`, opened and shown in `window`, with a live
    /// page of its own there.
    internal static (Guid Tab, Guid Page) LiveTab(CrestApp app, Engine engine, Guid workspace, Guid window, Guid space,
        string url = "https://source.example/") {
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, space, tab, new TabContent(url, View: null, Title: null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        var page = HostedPage(app, workspace, space, tab, window);
        app.Report(engine, new PageCreated(page));
        return (tab, page);
    }

    /// A new open tab at `address` with a live page showing it, unless
    /// `blank`, which the window shows, a minute after the last one.
    internal static (Guid Tab, Guid Page) ShowNewTab(CrestApp app, Engine engine, TestClock clock, Guid workspace, Guid window,
        Guid space, string address, bool blank = false) {
        clock.Now += TimeSpan.FromMinutes(1);
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, space, tab, new TabContent(address, null, "Page"), TabPlacement.Current, null,
            Shows: true, TabOpening.Beside));
        var page = HostedPage(app, workspace, space, tab, window);
        app.Report(engine, new PageCreated(page));
        if (!blank) app.Report(engine, new PageStateChanged(page, Showing(address)));
        app.Send(new ShowTab(window, space, tab));
        return (tab, page);
    }

    /// Registers WebKit as the default engine and Chromium beside it, neither
    /// showing a page, each recording what the core asks of it.
    internal static (Engine WebKit, RecordingEngine WebKitBinding, Engine Chromium, RecordingEngine ChromiumBinding) IdleEngines(
        CrestApp app) {
        var webKitBinding = new RecordingEngine();
        var chromiumBinding = new RecordingEngine();
        var webKit = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: true),
            webKitBinding.Run);
        var chromium = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.Required, IsDefault: false),
            chromiumBinding.Run);
        return (webKit, webKitBinding, chromium, chromiumBinding);
    }

    /// A live page for the fixture tab of `session`'s first Space, or for a
    /// Quick Window or Peek request when `transient`, hosted over a workspace of
    /// `kind` opened from `session`.
    internal static (CrestApp App, Engine Engine, Guid Page, Guid Workspace) NavigatingPage(JsonNode session,
        WorkspaceKind? kind = null, bool transient = false) {
        var (app, engine, _, workspace, window) = PageHost(session, kind);
        var page = Guid.NewGuid();
        var space = session["spaces"]![0]!;
        app.Send(new OpenPage(page, workspace, SpaceId(space), transient ? null : TabId(space, 0), window));
        app.Report(engine, new PageCreated(page));
        app.Drain();
        return (app, engine, page, workspace);
    }

    /// A desktop host whose clock the test moves, on an engine that can bring
    /// pages back, with one window open over a saved session whose one tab
    /// keeps its page loaded.
    internal static (CrestApp App, Engine Engine, RecordingEngine Binding, TestClock Clock, Guid Workspace, Guid Window, Guid Space,
        Guid KeptLoaded) ResidentHost() {
        var clock = new TestClock(new DateTimeOffset(2026, 9, 26, 12, 0, 0, TimeSpan.Zero));
        var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Desktop), clock, new TestIds());
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium,
            [.. EngineCapability.Required, EngineCapability.PageResidency], IsDefault: true), binding.Run);
        var fixture = SavedSession();
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        return (app, engine, binding, clock, workspace, window, fixture.Space, fixture.Tab);
    }

    /// A memory-only app over a two-Space saved session, with Chromium, which
    /// keeps extensions, as its default engine and WebKit, which keeps none.
    internal static (CrestApp App, Engine Chromium, RecordingEngine Binding, Guid Workspace, Guid First, Guid Second,
        Guid FirstProfile, Guid SecondProfile) ExtensionHost(DevicePlatform? platform = null, string? copyName = null) {
        var session = TwoSpaceSession();
        if (copyName is not null) session["spaces"]![1]!["name"] = copyName;
        var app = platform is null ? new CrestApp() : new CrestApp(new AppConfiguration(null, platform));
        var binding = new RecordingEngine();
        var chromium = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium,
            [.. EngineCapability.Required, EngineCapability.Extensions], IsDefault: true), binding.Run);
        app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: false), _ => { });
        var workspace = TestWorkspaces.Open(app, session);
        return (app, chromium, binding, workspace, SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!),
            ProfileId(session["spaces"]![0]!), ProfileId(session["spaces"]![1]!));
    }

    internal static InstalledExtension Installed(string id, bool changeable = true) =>
        new(id, Name: id, Version: "1.0", Description: "", Enabled: true, changeable, Permissions: ["Read your history"],
            FromWebStore: true, OptionsUrl: null);

    #endregion

    #region Actions - Navigation

    internal static PageSnapshot Showing(string url, string title = "", bool isLoading = false) =>
        PageSnapshot.Blank with { Url = url, Title = title, IsLoading = isLoading };

    /// Reports a new document at `url` that finishes titled `title`, and
    /// answers what it recorded.
    internal static IReadOnlyList<Change> Browse(CrestApp app, Engine engine, Guid page, string url, string title) {
        app.Report(engine, new NavigationStarted(page, url, SameDocument: false));
        app.Report(engine, new NavigationCommitted(page, url, SameDocument: false));
        app.Report(engine, new NavigationFinished(page, url, title));
        return Recorded(app);
    }

    /// Reports a move within the document to `url` that finishes titled
    /// `title`, as a feed shows a post.
    internal static void Move(CrestApp app, Engine engine, Guid page, string url, string title) {
        app.Report(engine, new NavigationStarted(page, url, SameDocument: true));
        app.Report(engine, new NavigationCommitted(page, url, SameDocument: true));
        app.Report(engine, new NavigationFinished(page, url, title));
    }

    /// Loads `tab`'s page in `window`, unless it already has one or takes
    /// none, as a Start Page does.
    internal static void Load(TestDevice device, Guid window, Guid space, Guid? tab) {
        if (tab is not { } id) return;
        try {
            device.ShowPage(window, space, id, PageSnapshot.Blank);
        } catch (Rejected) {
            // The tab's page is already open, or it has none to open.
        }
    }

    #endregion

    #region Actions - Reading

    /// The current tabs of a Space, in order.
    internal static List<TabState> CurrentTabs(CrestApp app, Guid workspace, Guid space) =>
        [.. app.Workspace(workspace).Current.Spaces.Single(held => held.Id == space).Tabs.Where(tab => tab.Placement == TabPlacement.Current)];

    internal static TabState FirstTab(NativeSessionAuthority authority) => authority.Current.Spaces[0].Tabs[0];

    /// The changes waiting in `app`, without the page's own live state, which
    /// takes a new document's address as it commits.
    internal static IReadOnlyList<Change> Recorded(CrestApp app) => [.. Own(app.Drain()).Where(change => change is not PageChanged)];

    internal static Rejection Refusal(CrestApp app, Intent intent) => Assert.Throws<Rejected>(() => app.Send(intent)).Rejection;

    /// The tab `window` shows in `space`, as the last window change says.
    internal static Guid? ShownTab(IReadOnlyList<Change> changes, Guid window, Guid space) =>
        changes.OfType<WindowChanged>().Last(change => change.Window.Id == window).Window.ShownTabs
            .SingleOrDefault(shown => shown.SpaceId == space)?.TabId;

    internal static PageLiveState Live(IReadOnlyList<Change> changes) => Assert.IsType<PageChanged>(Assert.Single(changes)).Page.Live;

    internal static IEnumerable<Guid> Unloaded(IReadOnlyList<Change> changes) => changes.OfType<PageUnloaded>().Select(unloaded => unloaded.PageId);

    /// The engine of the `CreatePage` that opened `page`, by the binding that ran it.
    internal static EngineKind CreatedOn(Guid page, RecordingEngine chromium, RecordingEngine webKit) =>
        chromium.Commands.OfType<CreatePage>().Any(command => command.PageId == page) ? EngineKind.Chromium
        : webKit.Commands.OfType<CreatePage>().Any(command => command.PageId == page) ? EngineKind.WebKit
        : throw new InvalidOperationException("No engine created the page.");

    internal static readonly ScriptDialogQuestion Confirmation =
        new(JavaScriptDialogKind.Confirm, "Leave?", "", "https://example.com/");

    #endregion
}
