using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether the person quits and stops the downloads in progress. Quitting
/// stops each on its engine, and the quit goes once the engines report them
/// stopped, or after a few seconds without word; keeping on browsing leaves
/// them running.
public sealed record AnswerQuitWithDownloads(Guid PromptId, bool Quits) : PromptIntent(PromptId) {
    #region Actions - Closing

    internal override void Apply(CoreTurn turn) {
        if (turn.Closing.QuitPromptId != PromptId) throw new Rejected(new UnknownPrompt(PromptId));
        if (Quits) turn.Closing.StopDownloads(turn);
        else turn.Closing.Finish(allowed: false, turn);
    }

    #endregion
}
