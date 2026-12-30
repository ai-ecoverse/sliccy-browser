using CrestCore.Application;

namespace CrestCore.Contracts;

/// Runs one Site Controls `Action` in the window and page `Context` names, in
/// one turn: delegating to its `BrowserCommand` when it wraps one, or running
/// its own behavior directly when it has no command.
public sealed record PerformSiteControlAction(SiteControlAction Action, CommandContext Context, SiteControlTarget? Target = null) : TurnIntent {
    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) {
        var app = turn.App;
        if (Target is { } target && (Context.WindowId != target.WindowId || Context.PageId != target.PageId
            || target.Require(app).SiteControlShowsError))
            throw new Rejected(new UnknownPage(target.PageId));
        var command = new CommandTurn(turn, Context);
        if (Target is null || command.Place.Allows(Action)) command.Perform(Action);
        app.Pages.RecoverShown(turn);
    }

    #endregion
}
