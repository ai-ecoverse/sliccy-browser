using CrestCore.Application;

namespace CrestCore.Contracts;

/// Runs the menu row `Choice` a platform's person chose, in the window and
/// page `Context` names, in one turn: the core commits what it owns and asks
/// the platform, through `PlatformActionRequested`, for what only the platform
/// can do. The choice checks afresh whether the action is still offered, or
/// available as a shortcut, on the `Surface` that showed a sidebar menu as it
/// stands now: room for a pin can go while the menu is open. A refusal the
/// person should hear about is published as `ShowRejectionNotice`, so no
/// platform decides whether to announce one.
public sealed record ChooseMenuEntry(MenuChoice Choice, CommandContext Context, SidebarMenuSurface? Surface = null) : TurnIntent {
    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) {
        Choice.Perform(new CommandTurn(turn, this));
        turn.App.Pages.RecoverShown(turn);
    }

    #endregion
}
