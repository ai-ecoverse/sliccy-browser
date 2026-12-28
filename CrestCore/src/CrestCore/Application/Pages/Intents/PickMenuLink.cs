using CrestCore.Application;

namespace CrestCore.Contracts;

/// The person picked the row of the engine's own menu that opens the link to
/// `Url`, in the page `PageId` names, in a new tab. An engine may name no page
/// for the tab it then offers, so this says which page the link came from, and
/// the tab opens as a link of that page. A page the core no longer hosts opens
/// nothing.
public sealed record PickMenuLink(Guid PageId, string Url) : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, CoreTurn turn) {
        if (pages.Hosted(PageId) is { } page) page.MenuLink = Url;
    }

    #endregion
}
