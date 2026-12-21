using CrestCore.Contracts;

namespace CrestCore.Application;

#region Types

/// What a menu turn had published when a row marked it: the changes waiting
/// in the app's pending batch, where a session commit announces what it did,
/// and how many the turn's own feed held.
internal sealed record MenuTurnMark(IReadOnlySet<Change> Pending, int Published);

#endregion

/// The turn a chosen menu row runs in: the app, the changes the turn
/// publishes, and the window and page the platform named. It commits intents
/// of every family the way their own routes do, asks the platform for what
/// only the platform can do, and announces a refusal the person should hear
/// about. What a row does is the row's own; nothing here is named for one.
internal sealed class MenuTurn {
    #region Variables

    /// The app the turn runs in.
    internal CrestApp App { get; }

    /// What the turn publishes.
    internal ChangeFeed Changes { get; }

    /// The window, page and reading direction the platform named.
    internal CommandContext Context { get; }

    /// The window that chose the row, when it is still open.
    internal Guid? WindowId { get; }

    #endregion

    #region Constructors

    private MenuTurn(CrestApp app, CommandContext context, ChangeFeed changes, Guid? windowId) {
        App = app;
        Context = context;
        Changes = changes;
        WindowId = windowId;
    }

    #endregion

    #region Actions - Creation

    /// The turn `ChooseMenuEntry` runs a choice in, for the window `context`
    /// names when it is open.
    internal static MenuTurn Create(CrestApp app, CommandContext context, ChangeFeed changes) {
        Guid? windowId = context.WindowId is { } id ? app.Device.OpenWindow(id)?.Id : null;
        return new(app, context, changes, windowId);
    }

    #endregion

    #region Actions - Committing

    /// Runs `command` as `PerformCommand` runs it, in this turn.
    internal void Perform(ShortcutCommand command) => CommandExecution.Create(App, Context, Changes).Perform(command);

    /// Commits `intent` when the session would take it, and answers whether
    /// it did. A refusal is announced when `announces`, and changes nothing.
    internal bool TryCommit(SessionIntent intent, bool announces) {
        if (App.Device.Attached(intent.WorkspaceId) is not { } workspace) return false;
        if (Device.Refusal(workspace, intent, App.Clock.Now, App.Pages) is { } refusal) {
            if (announces) Announce(refusal);
            return false;
        }
        intent.Commit(App, Changes);
        return true;
    }

    /// Commits a window intent in this turn.
    internal void Commit(WindowIntent intent) => App.Device.Handle(intent, App.DeviceTurn(Changes));

    /// Commits a page intent in this turn, and publishes the engines it
    /// changed.
    internal void Commit(PageIntent intent) {
        App.Pages.Handle(intent, new PageTurn(Changes, App.Issue, App.ClosePreparations));
        App.PublishEngines(Changes.Publish);
    }

    /// Commits a Space access intent in this turn.
    internal void Commit(SpaceAccessIntent intent) => App.Access.Handle(intent, Changes);

    /// Commits a shortcut intent in this turn, over the commands this device
    /// offers.
    internal void Commit(ShortcutIntent intent) =>
        App.Device.Handle(intent, new ShortcutTurn(Changes, Engines.OfferedCommands(App.RegisteredEngines(), App.Device.Platform)));

    /// Commits an intent about the manual setup in this turn.
    internal void Commit(SetupDraftIntent intent) => App.Device.Handle(intent, App.DeviceTurn(Changes));

    /// Commits a site permission intent in this turn.
    internal void Commit(SitePermissionIntent intent) => App.Device.Handle(intent, App.DeviceTurn(Changes));

    /// Commits a data deletion intent in this turn, after the guard its own
    /// route asks.
    internal void Commit(DataDeletionIntent intent) {
        intent.Guard(App.Device);
        App.DataDeletions.Handle(intent, Changes, App.Issue);
    }

    /// Commits an extension intent in this turn.
    internal void Commit(ExtensionIntent intent) => App.Extensions.Handle(intent, Changes, App.Issue);

    /// Commits an agent intent in this turn.
    internal void Commit(AgentIntent intent) => App.Device.Handle(intent, App.DeviceTurn(Changes));

    #endregion

    #region Actions - Reading

    /// What the turn has published so far, to read back with `ChangesSince`.
    internal MenuTurnMark Mark() => new(new HashSet<Change>(App.PendingChanges, ReferenceEqualityComparer.Instance),
        Changes.Published.Count);

    /// What the turn published since `mark`: what its commits announced in
    /// the app's pending batch, then its own feed's.
    internal IReadOnlyList<Change> ChangesSince(MenuTurnMark mark) => [
        .. App.PendingChanges.Where(change => !mark.Pending.Contains(change)), .. Changes.Published.Skip(mark.Published)
    ];

    #endregion

    #region Actions - Platform

    /// Keeps the current tabs' cards selected on unload. A mixed selection
    /// puts away its saved tabs in the same preparation, so a refusal leaves
    /// the whole selection alone.
    internal void UnloadTabs(MenuSpace scope, IReadOnlyList<Guid> tabIds, PutAwayTabs? putAway = null,
        SessionIntent? guard = null, PlatformAction? afterUnload = null) {
        if (!scope.Platform.Tabs.ManagesTabPageResidency) {
            if (putAway is not null) TryCommit(putAway, announces: false);
            if (tabIds.Count > 0) Request(new UnloadHostTabs(tabIds));
            if (afterUnload is not null) Request(afterUnload);
            return;
        }
        if (scope.WindowId is not { } windowId || putAway is not null && scope.Refusal(putAway) is not null) return;
        var tabs = tabIds.ToHashSet();
        var workspace = scope.Workspace;
        var spaceId = scope.Space.Id;
        var pages = App.Pages;
        IEnumerable<Page> AffectedPages() =>
            (putAway?.AffectedPages(workspace, pages) ?? [])
                .Concat(pages.PagesUnloaded(scope.WorkspaceId, spaceId, tabs).Where(page => page.UnloadsWithTab is not null));
        App.ClosePreparations.PrepareTabPages(workspace, windowId, AffectedPages, Changes, App.Issue, answer => {
            if (MenuSpace.Unlocked(App, scope.WorkspaceId, windowId, spaceId) is not { } current
                || tabs.Any(id => !current.Space.Tabs.Any(tab => tab.Id == id && !tab.Placement.IsDurable))
                || putAway?.TabIds.Any(id => !current.Space.Tabs.Any(tab => tab.Id == id && tab.Placement.IsDurable)) == true
                || guard is not null && current.Refusal(guard) is not null) return;
            putAway?.CommitPrepared(App, answer);
            if (tabs.Count > 0 && workspace.Current.ViewedSpace(spaceId) is { } space) {
                App.Device.HoldUnloaded(scope.WorkspaceId, space, tabs, answer);
                pages.UnloadTabs(scope.WorkspaceId, spaceId, tabs, new PageTurn(answer, App.Issue, App.ClosePreparations));
            }
            if (afterUnload is not null) answer.Publish(new PlatformActionRequested(windowId, afterUnload));
        });
    }

    /// Asks the window that chose the row, or the application when no window
    /// did, to perform `action`.
    internal void Request(PlatformAction action) => Changes.Publish(new PlatformActionRequested(WindowId, action));

    /// Tells the person why `refusal` changed nothing, through the window
    /// that chose the row.
    internal void Announce(Rejection refusal) => Request(new ShowRejectionNotice(refusal));

    #endregion
}
