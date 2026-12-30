using CrestCore.Application;

namespace CrestCore.Contracts;

/// The person hid the card of the session the document `Document` holds in
/// the page `PageId` names, until the page plays again. A page that shows
/// another document by now keeps its card.
public sealed record HideMediaSession(Guid PageId, string Document) : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, CoreTurn turn) {
        if (pages.Hosted(PageId)?.Media is { IsShown: true } session && session.Document == Document) session.Hide();
    }

    #endregion
}
