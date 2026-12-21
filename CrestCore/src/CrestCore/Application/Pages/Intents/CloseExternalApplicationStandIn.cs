using CrestCore.Application;

namespace CrestCore.Contracts;

/// Closes the tab a page opened only to hand a link to another app, once the
/// link was asked about or handed over (see `ExternalApplicationStandIn`): a
/// tab another tab's page opened that has still loaded nothing. Its window
/// shows the tab that opened it again, as going back from it would. Any other
/// page stays.
public sealed record CloseExternalApplicationStandIn(Guid PageId) : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, PageTurn turn) {
        var page = pages.Known(PageId);
        if (page.IsBlankOpenedTab && page.OpenerTabId is { } opener) pages.CloseOwner(page, turn, returningTo: opener);
    }

    #endregion
}
