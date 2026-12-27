using CrestCore.Application;

namespace CrestCore.Contracts;

/// A page's navigation failed as `Failure` describes, so the document it was
/// loading records nothing, and the page shows the failure until another
/// navigation begins. A site the person typed without a scheme, which Crest
/// tried over https, loads over http instead when https couldn't reach it.
public sealed record NavigationFailed(Guid PageId, PageFailure Failure) : PageEvent(PageId) {
    #region Actions - Pages

    internal override void Apply(Pages pages, Page page, CoreTurn turn) {
        // A Start Page waiting for its pick to start loading keeps showing,
        // unless the pick falls back to http, whose start it waits for instead.
        var waitsForPick = page.StartPageAddress is not null;
        page.StartPageAddress = null;
        if (Failure.ReplacedDocument) pages.Update(page, turn.Changes, () => page.NoteErrorDocument(Failure));
        if (page.TakeHttpFallback(Failure) is { } http && page.Phase.HoldsEnginePage) {
            try {
                if (waitsForPick) page.StartPageAddress = http;
                Navigate.Load(pages, turn, page.Id, (_, _) => http);
                return;
            } catch (Rejected) {
                // A page that can't load now, as in a Space locked since,
                // shows the failure it had.
                page.StartPageAddress = null;
            }
        }
        pages.Update(page, turn.Changes, () => page.Fail(Failure));
    }

    #endregion
}
