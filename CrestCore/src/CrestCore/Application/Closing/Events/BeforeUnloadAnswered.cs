using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether a page the core asked may go.
public sealed record BeforeUnloadAnswered(Guid PageId, bool Proceeds) : EngineEvent {
    #region Actions - Routing

    /// The preparation under way goes on to the next page, or ends not
    /// allowed when the page asks to stay. An answer the preparation no longer
    /// waits for, or from an engine that no longer hosts the page, changes
    /// nothing.
    internal override void Run(CoreTurn turn, Engine engine) {
        var app = turn.App;
        var preparations = app.ClosePreparations;
        if (preparations.Underway is not { } underway || underway.Awaiting != PageId
            || app.Pages.Hosted(PageId) is { } page && !ReferenceEquals(page.Engine, engine))
            return;
        underway.Awaiting = null;
        if (Proceeds) preparations.Advance(turn);
        else preparations.Finish(allowed: false, turn);
        app.AfterPageReport(turn);
    }

    #endregion
}
