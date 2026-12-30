using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// One question for a sheet or an alert, what it shows, and where it belongs:
/// to the page `PageId`, in whichever window shows it, or to the window
/// `WindowId` where no page asks, or to the window in front where neither is
/// named. One that `ComesForward` holds up leaving a page or quitting, so the
/// app comes forward with it.
public sealed record WaitingQuestion(Guid PromptId, Guid? PageId, Guid? WindowId, PromptSurface Surface, bool ComesForward);

/// The waiting questions, oldest first.
public sealed record WaitingQuestionList(IReadOnlyList<WaitingQuestion> Questions);

#endregion

/// Every question waiting on the person that a window asks in a sheet or an
/// alert, in the order they were asked: what pages and servers ask, whether to
/// go on with a download, and whether to quit with downloads in progress. A
/// platform whose pages find their own windows, as the Mac, iPhone and iPad do,
/// shows the first one in each window and the next once that one settles.
/// Where the core knows which window shows each page, `WindowPromptQueue`
/// lists them by window.
[RefreshedBy(
    typeof(ScriptDialogAsked),
    typeof(AuthenticationAsked),
    typeof(DownloadApprovalAsked),
    typeof(QuitWithDownloadsAsked),
    typeof(PromptSettled),
    typeof(WindowChanged),
    typeof(WindowClosed))]
public sealed record WaitingQuestions() : Query<WaitingQuestionList> {
    #region Actions - Answering

    internal override WaitingQuestionList Answer(CrestApp app) =>
        new([.. app.Prompts.Asked().Concat(app.EngineDownloads.Asked()).OrderBy(asked => asked.Arrival)
            .Select(asked => asked.Question).Concat(app.ClosePreparations.Asked())
            .Where(question => question.Surface.AsksInSheet)]);

    #endregion
}
