using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A device showing a session under test in its windows. Commands name the
/// window that issued them by `windowId`, and `Shown` answers what a window
/// shows after every commit so far.
internal sealed class TestDevice : IDisposable {
    private readonly CrestApp app;
    private readonly Dictionary<Guid, WindowState> windows = [];
    /// The answers the device holds, which every batch of changes may refresh.
    private readonly List<HeldAnswer> held = [];
    /// The engine the device's pages open on, once one opened.
    private Engine? engine;

    /// A device of `platform`, the Mac unless named, with a workspace of
    /// `kind`, persistent unless named, opened from `session`, a document in
    /// the stored format.
    public TestDevice(JsonNode session, WorkspaceKind? kind = null, DevicePlatform? platform = null) {
        app = new(new AppConfiguration(null, platform ?? DevicePlatform.Desktop), Clock, Ids);
        Workspace = TestWorkspaces.Open(app, session, kind);
    }

    /// The workspace of the session the device was made for.
    public Guid Workspace { get; }

    /// The session of the workspace the device was made for.
    public NativeSessionAuthority Authority => app.Workspace(Workspace);

    /// The pages open in every window.
    public IReadOnlyCollection<Page> Pages => app.Pages.All;

    /// The time the device's core stamps session intents with.
    public TestClock Clock { get; } = new(DateTimeOffset.UtcNow);

    /// The identities the device's core gives new records.
    public TestIds Ids { get; } = new();

    /// Opens another workspace of `kind` from `session` and answers it.
    public Guid Attach(JsonNode session, WorkspaceKind? kind = null) => TestWorkspaces.Open(app, session, kind);

    /// Opens a workspace that borrows `space`, a stored-format Space, of
    /// `owner`, the device's first workspace unless named, and answers it.
    public Guid Borrow(JsonNode space, Guid? owner = null) => TestWorkspaces.Borrow(app, owner ?? Workspace, space);

    /// The session of the workspace `workspace` names.
    public NativeSessionAuthority Session(Guid workspace) => app.Workspace(workspace);

    /// Registers the default engine, which supports `capabilities` beside
    /// the ones every engine must, and does what the core asks.
    public Engine Register(params EngineCapability[] capabilities) => Register(EngineKind.WebKit, capabilities);

    /// Registers `kind`, supporting `capabilities` beside the ones every
    /// engine must, as the default engine when it is the device's first.
    public Engine Register(EngineKind kind, params EngineCapability[] capabilities) {
        var registered = app.RegisterEngine(
            new EngineRegistration(kind, [.. EngineCapability.Required, .. capabilities], IsDefault: engine is null), _ => { });
        engine ??= registered;
        return registered;
    }

    /// Registers the default engine, which records what the core asks in `binding`.
    public Engine Register(RecordingEngine binding, params EngineCapability[] capabilities) => engine = app.RegisterEngine(
        new EngineRegistration(EngineKind.WebKit, [.. EngineCapability.Required, .. capabilities], IsDefault: true), binding.Run);

    /// Reports `engineEvent` from the device's engine and answers what changed.
    public IReadOnlyList<Change> Report(EngineEvent engineEvent) {
        app.Report(engine ??= Register(), engineEvent);
        var changes = app.Drain();
        Record(changes);
        return changes;
    }

    /// A window on the first session showing `space`, and `tabs` in the Spaces they name.
    public Guid Open(Guid? space, params (Guid Space, Guid? Tab)[] tabs) => OpenIn(Workspace, space, tabs);

    public Guid OpenIn(Guid workspace, Guid? space, params (Guid Space, Guid? Tab)[] tabs) {
        var id = Guid.NewGuid();
        Record(app.Send(new OpenWindow(id, workspace, Saved: false, CopyingWindowId: null, ShowingSpaceId: space,
            [.. tabs.Select(tab => new ShownTab(tab.Space, tab.Tab))], RestoresTabs: true)));
        return id;
    }

    /// A window on the first session showing what a fixture's legacy
    /// selection fields name.
    public Guid Showing(JsonNode session) => ShowingIn(Workspace, session);

    public Guid ShowingIn(Guid workspace, JsonNode session) => OpenIn(workspace,
        session["selectedSpaceID"] is { } space ? Guid.Parse(space["rawValue"]!.GetValue<string>()) : null,
        [.. session["spaces"]!.AsArray().Where(item => item!["selectedTabID"] is not null)
            .Select(item => (SpaceId(item!), (Guid?)Guid.Parse(item!["selectedTabID"]!["rawValue"]!.GetValue<string>())))]);

    public TAnswer Query<TAnswer>(Query<TAnswer> query) => app.Query(query);

    /// Holds the answer to `question` as a platform does, and fails on the
    /// first change that alters it without being one the question names.
    public HeldAnswer Hold<TAnswer>(Query<TAnswer> question) {
        var answer = new HeldAnswer(app, question);
        held.Add(answer);
        return answer;
    }

    /// A live page `window` hosts for `tab` in `space`, or for a Quick
    /// Window or Peek when `tab` is null, whose engine shows `snapshot`.
    public Guid ShowPage(Guid window, Guid space, Guid? tab, PageSnapshot snapshot) {
        engine ??= Register();
        var page = tab is { } shown && app.Pages.PageForTab(Workspace, window, shown) is { } open ? open.Id : Guid.NewGuid();
        if (app.Pages.All.All(open => open.Id != page)) Send(new OpenPage(page, Workspace, space, tab, window));
        app.Report(engine, new PageCreated(page));
        app.Report(engine, new PageStateChanged(page, snapshot));
        Record(app.Drain());
        return page;
    }

    /// Lets go of every page `tab` has, or only `window`'s, as unloading it
    /// does; a tab no window shows then stays without one.
    public void Unload(Guid tab, Guid? window = null) {
        foreach (var page in app.Pages.All.Where(page => page.TabId == tab && (window is null || page.WindowId == window)).ToArray())
            Send(new ReleasePage(page.Id, KeepsState: false));
    }

    public IReadOnlyList<Change> Send(Intent intent) {
        var changes = app.Send(intent);
        Record(changes);
        return changes;
    }

    public WindowState Shown(Guid window) {
        Record(app.Drain());
        return windows[window];
    }

    public Guid Space(Guid window) => Shown(window).ShownSpaceId;

    /// The tab `window` shows in `space`, or null for none.
    public Guid? Tab(Guid window, Guid space) => Shown(window).ShownTabs.SingleOrDefault(tab => tab.SpaceId == space)?.TabId;

    public void Dispose() => app.Dispose();

    private void Record(IReadOnlyList<Change> changes) {
        foreach (var change in changes.OfType<WindowChanged>()) windows[change.Window.Id] = change.Window;
        foreach (var answer in held) answer.Follow(changes);
    }
}
