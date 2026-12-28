using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the file of a download goes, as the platform resolved it or the person
/// chose it, or none to cancel the download. It describes itself without the
/// path.
public sealed record AnswerDownloadDestination(Guid PromptId, [property: Sensitive] string? Path) : PromptIntent(PromptId) {
    #region Actions - Downloads

    /// A file going somewhere names the record's file.
    internal override void Apply(CoreTurn turn) {
        var prompt = turn.App.EngineDownloads.Prompt(PromptId);
        prompt.Question.Answer(this, prompt, turn);
    }

    #endregion

    #region Actions - Description

    public override string ToString() => $"AnswerDownloadDestination {{ PromptId = {PromptId}, Path = <redacted> }}";

    #endregion
}
