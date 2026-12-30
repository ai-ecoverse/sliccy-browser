using CrestCore.Application;

namespace CrestCore.Contracts;

/// Keeps `State`, what the engine of the open page `PageId` needs to bring its
/// history back as it is now, with the tab's history on disk, so a relaunch
/// also returns to where the page was scrolled to. A host that can read it
/// from a live page sends it before the app may end, such as when it goes to
/// the background. The next change of the page's history replaces it. Nothing
/// is kept where the tab's history isn't. Refused for a page the core does not
/// host.
public sealed record KeepPageState(Guid PageId, byte[] State) : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, CoreTurn turn) {
        var page = pages.Known(PageId);
        pages.Histories?.Keep(page, State);
    }

    #endregion
}
