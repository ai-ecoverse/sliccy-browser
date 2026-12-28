using CrestCore.Contracts;

namespace CrestCore.Application;

/// Where a command acts: the window and page a context names, the workspace
/// they belong to, and the Space, tab and page the window shows. It says what
/// can run there, which a menu reads to draw its rows and a turn asks again
/// before it runs one.
internal sealed class CommandPlace {
    #region Variables

    internal CrestApp App { get; }

    /// The window, page and reading direction the platform named.
    internal CommandContext Context { get; }

    /// The window the context names, while it is open.
    internal Window? Window { get; }
    internal NativeSessionAuthority? Workspace { get; }
    internal Guid WorkspaceId => Workspace?.WorkspaceId ?? Guid.Empty;
    internal SpaceState? ShownSpace { get; }
    internal TabState? ShownTab { get; }

    /// The page a command about one page acts on: the one the context names,
    /// a Peek's included, else the shown tab's. A locked Space's page is none.
    internal CommandPage? CommandPage { get; }
    internal Guid? CommandPageId => hidesPage ? null : CommandPage?.Id ?? Context.PageId;

    /// The page the shown tab holds. A Peek has no tab, so page-wide controls
    /// such as Reader, translation, the inspector and content blocking still
    /// act on the tab's page underneath it.
    internal CommandPage? ShownPage { get; }

    /// What stands in front of the tab, front to back.
    internal IReadOnlyList<CommandFront> InFront { get; }

    /// What the window can say about its commands, while it is open.
    private readonly WindowCommandFacts? windowFacts;

    /// Whether the page is a locked Space's, which no command reads or acts on.
    private readonly bool hidesPage;

    internal InterfaceLayoutDirection LayoutDirection => Context.LayoutDirection;
    internal bool IsPrivate => Workspace?.IsPrivateBrowsing == true;
    internal bool IsShownSpaceLocked => Workspace is not null && ShownSpace is not null && Workspace.IsLocked(ShownSpace);

    #endregion

    #region Constructors

    /// The place `context` names in `app` as it stands. The caller holds the
    /// app's lock.
    internal CommandPlace(CrestApp app, CommandContext context) {
        App = app;
        Context = context;
        InFront = context.InFront is { Count: > 0 } standing ? [.. CommandFront.All.Where(standing.Contains)] : [];
        Window = context.WindowId is { } windowId ? app.Device.OpenWindow(windowId) : null;
        var named = context.PageId is { } pageId ? app.Pages.Hosted(pageId) : null;
        Workspace = (Window?.WorkspaceId ?? named?.WorkspaceId) is { } workspaceId ? app.Device.Attached(workspaceId) : null;
        if (Window is not null && Workspace is not null) {
            var session = Workspace.Current;
            Guid spaceId;
            Guid? tabId;
            lock (app.Device.Gate) {
                spaceId = context.SpaceId ?? Window.ShownSpaceId;
                tabId = Window.Tab(spaceId);
            }
            windowFacts = app.Device.CommandFacts(Window, Workspace, app.Pages, spaceId);
            ShownSpace = Device.Available(session, spaceId);
            ShownTab = tabId is { } shownId ? ShownSpace?.Tabs.FirstOrDefault(tab => tab.Id == shownId) : null;
        } else if (named is not null && Workspace is not null) {
            ShownSpace = Device.Available(Workspace.Current, context.SpaceId ?? named.SpaceId);
        }
        var tabPage = Window is not null && ShownTab is not null
            ? app.Pages.PageShowing(WorkspaceId, Window.Id, ShownTab.Id)
            : null;
        var page = named ?? tabPage;
        var shown = named is { TabId: not null } ? named : tabPage ?? named;
        hidesPage = IsShownSpaceLocked
            || page is not null && Workspace?.Current.ViewedSpace(page.SpaceId) is { } owner && Workspace.IsLocked(owner);
        if (hidesPage) return;
        CommandPage = page is not null ? new(page, context.PageFacts) : null;
        ShownPage = ReferenceEquals(shown, page) ? CommandPage : shown is not null ? new(shown, context.PageFacts) : null;
    }

    #endregion

    #region Actions - Availability

    /// Whether the window and page as they stand allow `command` to run.
    internal bool Allows(BrowserCommand command) => Obstacle(command) is null;

    /// Why `command` would do nothing here: what stands in front keeps it from
    /// running, or the first thing it needs is missing. Null while it can run.
    internal Rejection? Obstacle(BrowserCommand command) {
        if (InFront.Select(front => front.Obstacle(command)).OfType<Rejection>().FirstOrDefault() is { } covered) return covered;
        if (Conditions(command) is not { } conditions) return command.RunsWithoutWindow ? null : new NoWindowOpen();
        return command.Missing(conditions)?.Obstacle(conditions)
            ?? (command.ToggleAt(this) is { CanRun: false } ? new NoPageShown() : null);
    }

    /// What `call` would do here now, and how what shows it draws it.
    internal CommandReading Reading(CommandCall call) {
        var (face, obstacle) = (call.Command.FaceAt(this), Obstacle(call.Command));
        return new(call, face?.IsOn, obstacle, ObstacleLasts: obstacle is EngineLacksCapability, face?.Title,
            face is null || face.Symbol == call.Command.Symbol ? null : new SymbolMenuIcon(face.Symbol));
    }

    /// What `command` reads to know whether it can run here, or null where no
    /// window is open for it. A page outside any window, such as a Quick
    /// Window's, still has the commands that act on it.
    private CommandConditions? Conditions(BrowserCommand command) =>
        (windowFacts ?? (CommandPage is not null && command.ActsOnPage ? BarePage : null)) is { } window
            ? new(window, PageFacts, this) : null;

    /// A page alone, with no tab, split or folder about it.
    private WindowCommandFacts BarePage => new(ShownSpace?.Id, IsPrivate, ShownTab: null, HasArchivedTabs: false, TabCount: 0,
        StepsToTab: false, NumbersReachTab: false, SpaceCount: 0, HasRecentTab: false, ClearsOtherTabs: false, ClearsTabs: false, HasSplitCandidate: false,
        new SplitRoom(Index: 0, Count: 0), HasOpenFolder: false, HasPinnedRoom: false, PinnedCapacity: 0);

    /// What the platform says of the page a page's command acts on, or what
    /// the core knows of it where the platform says nothing. A fact nobody
    /// gave is a no, but for Reader where the platform finds out only once it
    /// is asked for.
    private CommandPageFacts PageFacts => hidesPage ? new(HasDocument: false) : Context.PageFacts ?? new(
        HasDocument: CommandPage?.HasDocument == true, CanToggleReaderMode: !App.Device.Platform.Pages.RequiresReaderFacts);

    /// Whether `action` can run: the page's own engine offers it, and the
    /// window and page allow it.
    internal bool Allows(SiteControlAction action) =>
        CommandPage is { } page && !page.Page.SiteControlShowsError
        && action.IsOffered(App.Device.Platform, page.Supports)
        && (action.Command is { } command ? Allows(command) : action.IsAvailable(this));

    /// What `predicate` reads from the facts the platform gave about its
    /// page, or `defaultWhenAbsent` when it gave none.
    internal bool PageAllows(Func<CommandPageFacts, bool> predicate, bool defaultWhenAbsent = true) =>
        Context.PageFacts is { } facts ? predicate(facts) : defaultWhenAbsent;

    #endregion
}
