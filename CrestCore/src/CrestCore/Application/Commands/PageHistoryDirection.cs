using CrestCore.Contracts;

namespace CrestCore.Application;

/// Which way a page history command steps: back one entry or forward one entry,
/// each carrying its step offset and the rule that permits stepping.
internal sealed class PageHistoryDirection {
    #region Static Variables

    internal static readonly PageHistoryDirection Back = new(
        offset: -1,
        canStep: (page, app) => page.Live.CanGoBack
            && (page.History.CanGoBack || page.OpenerTabId is null || app.ClosePreparations.Underway is null));

    internal static readonly PageHistoryDirection Forward = new(
        offset: 1,
        canStep: (page, _) => page.Live.CanGoForward);

    internal static IReadOnlyList<PageHistoryDirection> All { get; } = [Back, Forward];

    #endregion

    #region Variables

    private readonly int offset;
    private readonly Func<CommandPage, CrestApp, bool> canStep;

    #endregion

    #region Constructors

    private PageHistoryDirection(int offset, Func<CommandPage, CrestApp, bool> canStep) {
        this.offset = offset;
        this.canStep = canStep;
    }

    #endregion

    #region Actions - Stepping

    /// Whether the command page at `place` has an entry this way to step to.
    internal bool CanStep(CommandPlace place) => place.CommandPage is { } page && canStep(page, place.App);

    /// Steps the command page's history in this direction when the page's live
    /// state allows it.
    internal void Step(CommandTurn turn) {
        if (turn.Place.CommandPage is { } page && CanStep(turn.Place)) turn.Commit(new StepHistory(page.Id, offset));
    }

    #endregion
}
