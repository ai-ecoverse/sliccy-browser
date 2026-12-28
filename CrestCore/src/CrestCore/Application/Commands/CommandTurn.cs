using CrestCore.Contracts;

namespace CrestCore.Application;

#region Types

/// What a command turn had published when a row marked it: the changes waiting
/// in the app's pending batch, where a session commit announces what it did,
/// and how many the turn's own feed held.
internal sealed record CommandTurnMark(IReadOnlySet<Change> Pending, int Published);

#endregion

/// What everything a person or an agent does runs in, whether a key, a button
/// or a menu's row asks for it: the core's turn, who asked, and the place it
/// acts. It commits intents as the host's own sends do, asks the platform for
/// what only the platform can do, and announces a refusal the person should
/// hear about. What a command or a row does is its own; nothing here is named
/// for one.
internal sealed class CommandTurn {
    #region Variables

    /// The core's turn everything runs in.
    internal CoreTurn Turn { get; }
    internal CrestApp App => Turn.App;
    internal ChangeFeed Changes => Turn.Changes;

    /// Who asked.
    internal CommandCaller Caller { get; }

    /// Where it acts, as the turn found it.
    internal CommandPlace Place { get; }

    /// The window that hears what the turn asks of the platform, or null for
    /// the application.
    internal Guid? WindowId => Caller.WindowAt(Place);

    #endregion

    #region Constructors

    private CommandTurn(CoreTurn turn, CommandCaller caller, CommandPlace place) {
        Turn = turn;
        Caller = caller;
        Place = place;
    }

    /// The turn a command named outright runs in, where `context` says.
    internal CommandTurn(CoreTurn turn, CommandContext context) : this(turn, CommandCaller.Direct, new(turn.App, context)) { }

    /// The turn the row `entry` chose runs in, where its context says.
    internal CommandTurn(CoreTurn turn, ChooseMenuEntry entry)
        : this(turn, new CommandCaller(entry), new(turn.App, entry.Context)) { }

    #endregion

    #region Actions - Performing

    /// Runs the command `call` names when this platform and its engines offer
    /// it and the place allows it.
    internal void Perform(CommandCall call) {
        var command = call.Command;
        if (command.IsOffered(App.Device.Platform, App.RegisteredEngines().Offered.Contains) && Place.Allows(command))
            command.Perform(Directly());
    }

    /// Runs `action` when this platform and its engines offer it.
    internal void Perform(SiteControlAction action) {
        if (action.IsOffered(App.Device.Platform, App.RegisteredEngines().Offered.Contains)) action.Perform(Directly());
    }

    /// This turn as a command named outright runs in it, so a command does
    /// the same from a menu's row as from its key.
    internal CommandTurn Directly() => Caller.ChoseRow ? new(Turn, CommandCaller.Direct, Place) : this;

    #endregion

    #region Actions - Committing

    /// A fresh identity for a record the turn makes.
    internal Guid NextId() => Turn.Ids.Next();

    /// Commits `intent` in this turn. A refusal is thrown, as the intent
    /// throws it when the host sends it.
    internal void Commit(TurnIntent intent) => Turn.Commit(intent);

    /// Commits `intent` when the session would take it, and answers whether
    /// it did. A refusal is announced when `announces`, and changes nothing.
    internal bool TryCommit(SessionIntent intent, bool announces) {
        if (App.Device.Attached(intent.WorkspaceId) is not { } workspace
            || Refuses(Device.Refusal(workspace, intent, App.Clock.Now, App.Pages), announces)) return false;
        Commit(intent);
        return true;
    }

    /// Commits `intent` unless a lock refuses it, and answers whether it did.
    /// A refusal is announced when `announces`, and erases nothing.
    internal bool TryCommit(DataDeletionIntent intent, bool announces) {
        if (Refuses(intent.Refusal(App.Device), announces)) return false;
        Commit(intent);
        return true;
    }

    /// Whether `refusal` stops what the turn was asked for, announced when
    /// `announces`.
    private bool Refuses(Rejection? refusal, bool announces) {
        if (refusal is not null && announces) Announce(refusal);
        return refusal is not null;
    }

    #endregion

    #region Actions - Reading

    /// What the turn has published so far, to read back with `ChangesSince`.
    internal CommandTurnMark Mark() => new(new HashSet<Change>(App.PendingChanges, ReferenceEqualityComparer.Instance),
        Changes.Published.Count);

    /// What the turn published since `mark`: what its commits announced in
    /// the app's pending batch, then its own feed's.
    internal IReadOnlyList<Change> ChangesSince(CommandTurnMark mark) => [
        .. App.PendingChanges.Where(change => !mark.Pending.Contains(change)), .. Changes.Published.Skip(mark.Published)
    ];

    #endregion

    #region Actions - Platform

    /// Lets the pages of the open tabs `tabIds` go once the Peeks over them
    /// agree, keeping their cards selected, and then has the window do
    /// `afterUnload`. A mixed selection puts away its saved tabs in the same
    /// preparation, so a refusal leaves the whole selection alone. A platform
    /// that keeps its tabs' pages itself unloads them when it is told to.
    internal void UnloadTabs(MenuSpace scope, IReadOnlyList<Guid> tabIds, PutAwayTabs? putAway = null,
        SessionIntent? guard = null, ClearSidebarSelection? afterUnload = null) {
        if (scope.WindowId is not { } windowId || putAway is not null && scope.Refusal(putAway) is not null) return;
        var tabs = tabIds.ToHashSet();
        var workspace = scope.Workspace;
        var spaceId = scope.Space.Id;
        var pages = App.Pages;
        var releases = scope.Platform.Tabs.ManagesTabPageResidency;
        IEnumerable<Page> AffectedPages() =>
            (putAway is null ? [] : pages.Affected(scope.WorkspaceId, windowId, putAway.Dismissal(workspace)))
                .Concat(pages.PagesUnloaded(scope.WorkspaceId, spaceId, tabs)
                    .Where(page => page.UnloadsWithTab is not null && (releases || page.WindowId == windowId)));
        App.ClosePreparations.PrepareTabPages(workspace, windowId, AffectedPages, Turn, answering => {
            if (MenuSpace.Unlocked(App, scope.WorkspaceId, windowId, spaceId) is not { } current
                || tabs.Any(id => !current.Space.Tabs.Any(tab => tab.Id == id && !tab.Placement.IsDurable))
                || putAway?.TabIds.Any(id => !current.Space.Tabs.Any(tab => tab.Id == id && tab.Placement.IsDurable)) == true
                || guard is not null && current.Refusal(guard) is not null) return;
            putAway?.CommitPrepared(App, answering.Changes);
            if (tabs.Count > 0 && !releases) {
                answering.Changes.Publish(new PlatformActionRequested(windowId, new UnloadHostTabs(spaceId, [.. tabs])));
            } else if (tabs.Count > 0 && workspace.Current.ViewedSpace(spaceId) is { } space) {
                App.Device.HoldUnloaded(scope.WorkspaceId, space, tabs, answering.Changes);
                pages.UnloadTabs(scope.WorkspaceId, spaceId, tabs, answering);
            }
            if (afterUnload is not null) answering.Changes.Publish(new PlatformActionRequested(windowId, afterUnload));
        });
    }

    /// Asks the window that hears the turn, or the application when none does,
    /// to perform `action`.
    internal void Request(PlatformAction action) => Changes.Publish(new PlatformActionRequested(WindowId, action));

    /// Tells the person why `refusal` changed nothing, through the window
    /// that hears the turn.
    internal void Announce(Rejection refusal) => Request(new ShowRejectionNotice(refusal));

    #endregion
}
