using CrestCore.Contracts;

namespace CrestCore.Application;

/// What a download's prompt asks: where its file goes, whether to keep a file
/// its engine warned about, or whether to go on with one the core judged
/// dangerous, which holds back the engine's destination request. Each question
/// takes the answers that fit it and rejects the rest.
internal sealed class EngineDownloadQuestion {
    #region Static Variables

    /// The question the platform's file chooser answers.
    public static readonly EngineDownloadQuestion Destination = new(asksAboutEngineWarning: false, answerApproval: Mismatched,
        answerDestination: (answer, prompt, turn) => {
            var engineDownloads = turn.App.EngineDownloads;
            var download = prompt.Download;
            // A path that names no file on this device is refused before anything settles, so the
            // question keeps waiting, and the record it makes is ready before the prompt goes.
            SetDownloadDestination? destined = null;
            var requiresFilename = turn.App.Device.Platform.Downloads.RequiresDestinationFilename;
            if (answer.Path is { } path && (path.Length > 0 || requiresFilename)) {
                if (EngineDownloads.LocalFileAddress(path, requiresFilename) is not { } address)
                    throw new Rejected(new InvalidDownloadDestination(answer.PromptId));
                if (download.IsLive) destined = new(download.DownloadId, address, System.IO.Path.GetFileName(path));
            }
            engineDownloads.Settle(answer.PromptId, turn.Changes);
            if (destined is not null) engineDownloads.Record(destined, turn.Changes);
            turn.Issue(download.Engine, new SettleDownloadDestination(answer.PromptId, answer.Path));
        }, asksForDestination: true);
    public static readonly EngineDownloadQuestion Approval = new(asksAboutEngineWarning: true,
        answerApproval: (answer, prompt, turn) => {
            var engineDownloads = turn.App.EngineDownloads;
            var download = prompt.Download;
            engineDownloads.Settle(answer.PromptId, turn.Changes);
            if (answer.Approved) {
                turn.Issue(download.Engine, new ApproveEngineDownload(download.ProfileId, download.EngineId, download.ApprovalToken ?? ""));
            } else {
                engineDownloads.Cancel(download, turn);
                engineDownloads.Record(new CancelDownload(download.DownloadId, EngineDownloads.CanceledMessage), turn.Changes);
                engineDownloads.End(download, turn.Changes);
            }
        }, answerDestination: Mismatched);
    public static readonly EngineDownloadQuestion Risk = new(asksAboutEngineWarning: false,
        answerApproval: (answer, prompt, turn) => {
            var engineDownloads = turn.App.EngineDownloads;
            var download = prompt.Download;
            engineDownloads.Settle(answer.PromptId, turn.Changes);
            var held = prompt.Held!;
            if (answer.Approved && engineDownloads.SpaceOf(held.Download) is { } space) {
                download.ReasonsApproved = true;
                engineDownloads.AskDestination(download, held, space, turn.Changes);
            } else {
                turn.Issue(download.Engine, new SettleDownloadDestination(held.PromptId, Path: null));
                engineDownloads.Record(new CancelDownload(download.DownloadId,
                    answer.Approved ? EngineDownloads.CanceledMessage : EngineDownloads.DeclinedMessage), turn.Changes);
                engineDownloads.End(download, turn.Changes);
            }
        }, answerDestination: Mismatched);

    public static IReadOnlyList<EngineDownloadQuestion> All { get; } = [Destination, Approval, Risk];

    #endregion

    #region Variables

    /// The prompt asks about a warning the engine raised, so it settles when
    /// the engine resolves that warning or raises another.
    public bool AsksAboutEngineWarning { get; }

    /// The platform's file chooser answers this question.
    public bool AsksForDestination { get; }

    private readonly Action<AnswerDownloadApproval, EngineDownloads.Waiting, CoreTurn> answerApproval;
    private readonly Action<AnswerDownloadDestination, EngineDownloads.Waiting, CoreTurn> answerDestination;

    #endregion

    #region Constructors

    private EngineDownloadQuestion(bool asksAboutEngineWarning,
        Action<AnswerDownloadApproval, EngineDownloads.Waiting, CoreTurn> answerApproval,
        Action<AnswerDownloadDestination, EngineDownloads.Waiting, CoreTurn> answerDestination,
        bool asksForDestination = false) {
        AsksAboutEngineWarning = asksAboutEngineWarning;
        AsksForDestination = asksForDestination;
        this.answerApproval = answerApproval;
        this.answerDestination = answerDestination;
    }

    #endregion

    #region Actions - Answers

    /// Whether the person keeps the file `prompt`, which asks this question, is about.
    public void Answer(AnswerDownloadApproval answer, EngineDownloads.Waiting prompt, CoreTurn turn) =>
        answerApproval(answer, prompt, turn);

    /// Where the file `prompt`, which asks this question, is about goes.
    public void Answer(AnswerDownloadDestination answer, EngineDownloads.Waiting prompt, CoreTurn turn) =>
        answerDestination(answer, prompt, turn);

    /// An answer to a question the prompt does not ask.
    private static void Mismatched(PromptIntent answer, EngineDownloads.Waiting prompt, CoreTurn turn) =>
        throw new Rejected(new PromptAnswerMismatch(answer.PromptId));

    #endregion
}
