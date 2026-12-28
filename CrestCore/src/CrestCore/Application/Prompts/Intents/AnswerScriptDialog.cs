using CrestCore.Application;

namespace CrestCore.Contracts;

/// The person answered a script dialog: whether they accepted it, and the text
/// a prompt dialog took, which it describes itself without.
public sealed record AnswerScriptDialog(Guid PromptId, bool Accepted, [property: Sensitive] string? Text) : PromptIntent(PromptId) {
    #region Actions - Prompts

    internal override void Apply(CoreTurn turn) =>
        turn.App.Prompts.Answer<ScriptDialogQuestion>(PromptId, new SettleScriptDialog(PromptId, Accepted, Text), turn);

    #endregion

    #region Actions - Description

    public override string ToString() => $"AnswerScriptDialog {{ PromptId = {PromptId}, Accepted = {Accepted}, Text = <redacted> }}";

    #endregion
}
