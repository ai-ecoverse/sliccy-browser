using CrestCore.Application;

namespace CrestCore.Contracts;

/// The agent connected as `SessionId` runs `Command` on the tab `TabId`, which
/// it uses, as the person's own keys and menus run it. `Context` names the
/// tab's page and the window that hears what the platform does for it, and
/// `PersonAgreed` says the person was asked and agreed. Refused with
/// `AgentCommandUnavailable` for a command no agent may run,
/// `AgentCommandNeedsPerson` for one the person hasn't agreed to, and why the
/// command would do nothing there while it can't run.
public sealed record PerformAgentCommand(Guid SessionId, Guid TabId, BrowserCommand Command, CommandContext Context, bool PersonAgreed)
    : AgentIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) {
        if (!Command.IsOfferedToAgents(turn.App)) throw new Rejected(new AgentCommandUnavailable(Command));
        if (Command.Agents.AsksPerson && !PersonAgreed) throw new Rejected(new AgentCommandNeedsPerson(Command));
        new CommandTurn(turn, Context, device.AgentTarget(SessionId, TabId)).Perform(new CommandCall(Command));
        turn.App.Pages.RecoverShown(turn);
    }

    #endregion
}
