using CrestCore.Application;

namespace CrestCore.Contracts;

/// A question the engine raises with the person, or takes back, which its
/// `PromptId` names until the core settles it.
public abstract record PromptEvent(Guid PromptId) : EngineEvent {
    #region Abstract Methods

    /// Applies what `engine` reported about the prompt: publishes what the
    /// person is asked or what settled, or hands the engine an answer the
    /// core gives at once.
    internal abstract void Apply(Prompts prompts, Engine engine, CoreTurn turn);

    #endregion

    #region Actions - Routing

    /// A review a window shows forgets a question its engine withdrew.
    internal sealed override void Run(CoreTurn turn, Engine engine) {
        turn.App.Prompts.Report(this, engine, turn);
        turn.App.Extensions.Unasked(turn.Changes);
    }

    #endregion
}
