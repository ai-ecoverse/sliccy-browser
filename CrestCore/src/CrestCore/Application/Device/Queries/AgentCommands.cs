using CrestCore.Application;

namespace CrestCore.Contracts;

/// Every command the agent connected as `SessionId` may run on the tab
/// `TabId`, which it uses, in the catalog's order. A command says itself
/// whether agents may run it, so a new one is here once it does. `Context`
/// names the tab's page, as `PerformAgentCommand`'s does.
public sealed record AgentCommands(Guid SessionId, Guid TabId, CommandContext Context) : Query<IReadOnlyList<AgentCommand>> {
    #region Actions - Answering

    internal override IReadOnlyList<AgentCommand> Answer(CrestApp app) {
        var place = new CommandPlace(app, Context, app.Device.AgentTarget(SessionId, TabId));
        return [.. BrowserCommand.All.Where(command => command.IsOfferedToAgents(app))
            .Select(command => new AgentCommand(command, command.Agents.AsksPerson, place.Obstacle(command)))];
    }

    #endregion
}
