using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Keeps a Quick Window's or Peek's page, `PageId`, as a new tab of a Space
/// in `Placement`'s section, after the tab the window that asked shows there.
/// The core gives the tab its identity and the address the page shows. When
/// `Shows`, that window shows it and its Space; otherwise the tab opens behind
/// the one that window shows, as a link the person opens in the background
/// does, and the window's recent tabs list it. The tab takes the page itself
/// when the page's engine can move it between windows and the page already
/// lives in that Space; the core says which in `TransientPagePromoted`. Either
/// way the tab wears the icon the page already found from the start. Refused
/// when the page was already kept or archived, when its own Space no longer
/// keeps its profile, when either Space is locked or being deleted, and when
/// the page would come into the managed account's Space or leave it.
public sealed record PromoteTransientPage(Guid WorkspaceId, Guid WindowId, Guid PageId, Guid SpaceId, TabPlacement Placement,
    bool Shows) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    /// Keeps the page as a new tab at the address it shows, after the one the
    /// issuing window shows in the Space, which that window then shows when
    /// the intent asks. The tab takes the live page when the page lives in
    /// that Space and its engine can move it between windows.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        workspace.RequirePendingTransient(PageId);
        var page = workspace.Known(PageId, turn.Pages);
        var source = workspace.Editable(turn.Basis, page.SpaceId);
        if (source.ProfileId != page.ProfileId) throw new Rejected(new PageProfileMismatch(page.Id, source.Id));
        var destination = workspace.Editable(turn.Basis, SpaceId);
        if (source.IsManaged != destination.IsManaged) throw new Rejected(new ManagedSpaceKeepsApart(source.IsManaged ? source.Id : destination.Id));
        var edited = BrowserTabCollection.Restore(destination);
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        var tab = BrowserTab.Restore(workspace.NewTab(turn.Ids.Next(), new TabContent(page.Address, View: null, page.Title),
            Placement, turn.Now));
        var favicon = page.Icon is { } icon && page.Address is { } address
            && new WebAddress(icon.Url).IsSamePage(new WebAddress(address)) && tab.WearPageIcon(icon.Url, icon.Accent)
                ? new SessionFaviconUpdate(tab.Id, Adopts: true, page.Id)
                : null;
        var shown = followUp.Window?.Tab(destination.Id);
        edited.InsertTab(tab, shown is { } current ? edited.InsertionIndexAfter(current) : null);
        if (Shows) followUp.ShowTab(destination.Id, tab.Id).ShowSpace(destination.Id);
        else followUp.OpenBehind(destination.Id, tab.Id, after: shown, counts: true);
        var adopts = page.MovesBetweenWindows && page.SpaceId == destination.Id && page.ProfileId == destination.ProfileId;
        return new(turn.Basis.Replacing(edited.Capture(destination)), SyncStaging.Creation, followUp,
            new SessionTabEvents([], favicon, new SessionTransientPromotion(page.Id, tab.Id, adopts))
                .Opening(WindowId, destination.Id, tab.Id), Completes: page.Id);
    }

    #endregion

    #region Actions - Routing

    /// A kept page is no longer remembered as one its owner unloaded.
    internal override void Commit(CrestApp app, ChangeFeed changes) {
        base.Commit(app, changes);
        app.Pages.ForgetUnloaded(PageId);
        if (app.Pages.Hosted(PageId) is not { } page) return;
        if (page.HasQuickWindowFrame)
            page.QuickWindowPromotionDeadline = app.Pages.QuickWindowHandoffDeadline;
        var promotion = app.PendingChanges.OfType<TransientPagePromoted>().LastOrDefault(change => change.PageId == PageId);
        if (promotion is { AdoptsPage: true }) page.PromotionDestination = (WindowId, promotion.TabId);
    }

    #endregion
}
