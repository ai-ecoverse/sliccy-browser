using CrestCore.Application;

namespace CrestCore.Contracts;

/// A page's navigation took effect at `Url`. A new document begins a record
/// of its own; a move within the document begins one only when it reaches
/// another page, since a fragment is part of the page it names. The page's tab
/// takes the address of a new record at once: the document may be on screen
/// long before it finishes, if it ever does, and what the page keeps when it
/// closes, or the app quits, comes back only to a tab that shows its address.
/// The title, icon and visit wait for `NavigationFinished`.
public sealed record NavigationCommitted(Guid PageId, string Url, bool SameDocument) : PageEvent(PageId) {
    #region Actions - Pages

    internal override void Apply(Pages pages, Page page, CoreTurn turn) {
        var begins = false;
        pages.Update(page, turn.Changes, () => begins = page.Commit(Url, SameDocument, turn.Ids));
        if (begins && page.TabId is { } tabId)
            pages.Edit(page, new CommittedAddressRecord(page.Id, page.SpaceId, pages.Clock.Now, tabId, Url, SameDocument), turn.Changes);
    }

    #endregion
}
