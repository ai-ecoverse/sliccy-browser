using CrestCore.Application;

namespace CrestCore.Contracts;

/// An answer to a question waiting on the person. A prompt lasts until the
/// person answers it, its engine withdraws it or its page goes, and is never
/// saved or synced.
public abstract record PromptIntent(Guid PromptId) : TurnIntent {
    #region Abstract Methods

    /// Answers the prompt in the area of the app that asked it, publishing
    /// what the answer changed. Refused with `UnknownPrompt` for
    /// a prompt that no longer waits, and `PromptAnswerMismatch` for an answer
    /// to another kind of question.
    internal abstract void Apply(CoreTurn turn);

    #endregion

    #region Actions - Routing

    /// An answer that reaches the core bare is refused with
    /// `PromptAnswerNeedsWindow` where the platform answers prompts only
    /// through windows, changing nothing; `AnswerWindowPrompt` applies its
    /// answer itself, after its window check, and never runs it here.
    internal sealed override void Run(CoreTurn turn) {
        if (turn.App.Device.Platform.Prompts.AnswersOnlyThroughWindows) throw new Rejected(new PromptAnswerNeedsWindow(PromptId));
        Apply(turn);
    }

    #endregion
}
