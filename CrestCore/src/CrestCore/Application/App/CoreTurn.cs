using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// What an intent, an engine's report or work the core starts itself runs in,
/// under the app's lock: the app, where it publishes what it changed, and the
/// time it happens at, which the whole turn shares. A delayed answer runs in a
/// turn of its own, never in the one that asked.
internal sealed class CoreTurn(CrestApp app, ChangeFeed changes) {
    #region Variables

    internal CrestApp App => app;
    internal ChangeFeed Changes => changes;
    internal DateTimeOffset Now { get; } = app.Clock.Now;

    /// Where the identities the turn gives new records come from.
    internal IIdSource Ids => app.Ids;

    /// The pages the windows host.
    internal Pages Pages => app.Pages;

    /// The commands this device offers now, which its shortcuts are read over.
    internal IReadOnlyList<BrowserCommand> Offered => Engines.OfferedCommands(app.RegisteredEngines(), app.Device.Platform);

    /// Where the turn asks pages whether they may go.
    internal ClosePreparations Closing => app.ClosePreparations;

    #endregion

    #region Actions - Engines

    /// Hands `engine` a command, which reaches it once the core lets go of its
    /// lock.
    internal void Issue(Engine engine, EngineCommand command) => app.Issue(engine, command);

    #endregion

    #region Actions - Committing

    /// Runs another intent in this turn. A refusal is thrown, as the intent
    /// throws it when the host sends it.
    internal void Commit(TurnIntent intent) => intent.Run(this);

    #endregion
}
