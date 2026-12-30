using CrestCore.Application;

namespace CrestCore.Contracts;

/// A document in a page opened a script dialog, which waits for the core's
/// `SettleScriptDialog`.
public sealed record ScriptDialogOpened(Guid PromptId, Guid PageId, ScriptDialogQuestion Question) : PromptEvent(PromptId) {
    #region Actions - Prompts

    /// Its window shows it as `ScriptDialogSurface` shows its kind, in front
    /// when a closing window waits for the answer.
    internal override void Apply(Prompts prompts, Engine engine, CoreTurn turn) {
        var surface = ScriptDialogSurface.Of(Question.Kind);
        if (prompts.Raised(engine, PromptId, PageId, Question, new SettleScriptDialog(PromptId, Accepted: false, Text: null), turn,
                context => surface.Surface(Question, context), asksToLeavePage: surface.AsksToLeavePage)) {
            turn.Changes.Publish(new ScriptDialogAsked(PromptId, PageId, Question));
            if (surface.AsksToLeavePage) turn.App.ClosePreparations.ShowQuestion(PageId, turn);
        }
    }

    #endregion
}
