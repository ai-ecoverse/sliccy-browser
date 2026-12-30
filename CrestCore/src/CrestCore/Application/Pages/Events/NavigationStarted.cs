using CrestCore.Application;

namespace CrestCore.Contracts;

/// A page began navigating to `Url`: a load that will replace its document,
/// or, when `SameDocument`, a move within the document it shows, such as
/// `history.pushState` or a fragment. Nothing is recorded until the
/// navigation takes effect.
public sealed record NavigationStarted(Guid PageId, string Url, bool SameDocument) : PageEvent(PageId) {
    #region Actions - Pages

    /// A navigation to another document of a site chosen for another
    /// registered engine moves the page there, which loads it instead. A page
    /// another page opened stays on its opener's engine: moving it would cut
    /// it off from the page that opened it, as a sign-in window's redirects
    /// would. A navigation that replays the page's history stays on the
    /// engine that holds it: going back or forward is not a new navigation. So
    /// does a reload: a page a redirect left on another engine than its site's
    /// keeps the sign-in made there, which the chosen engine doesn't have. A
    /// Start Page that keeps the page behind it takes the address its palette
    /// pick started loading there, and only that address, at the page's first
    /// start: a page that starts loading anything else first leaves the Start
    /// Page up.
    internal override void Apply(Pages pages, Page page, CoreTurn turn) {
        if (!SameDocument) pages.Update(page, turn.Changes, () => page.Begin(Url));
        if (!SameDocument && page.StartPageAddress is not null) {
            var picked = page.IsStartPageAddress(Url);
            page.StartPageAddress = null;
            if (picked && page.TabId is { } tabId)
                pages.Edit(page, new StartPageAddressRecord(page.Id, page.SpaceId, pages.Clock.Now, tabId, Url), turn.Changes);
        }
        if (!SameDocument && !page.OpenedByPage && !page.History.Replays(Url) && !page.Shows(Url) && pages.Shown(page) is { } space
            && pages.Chosen(space, Url) is { } chosen && !ReferenceEquals(chosen, page.Engine))
            pages.Rehost(page, chosen, Url, RehostReason.SiteChoice, turn);
    }

    #endregion
}
