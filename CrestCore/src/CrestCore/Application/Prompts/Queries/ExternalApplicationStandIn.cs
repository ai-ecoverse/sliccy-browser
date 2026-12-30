using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// The page that asks about an app link in place of the page that followed
/// it, or none.
public sealed record ExternalApplicationAsker(Guid? PageId);

#endregion

/// The page that asks, in place of the page `PageId`, about an app link that
/// page opened in a new window: the tab it opened, which its window shows in
/// its place and which has loaded nothing, as an engine leaves the window a
/// script opened for the link. None while the page shows itself, or when its
/// window shows no such tab.
public sealed record ExternalApplicationStandIn(Guid PageId) : Query<ExternalApplicationAsker> {
    #region Actions - Answering

    internal override ExternalApplicationAsker Answer(CrestApp app) {
        if (app.Prompts.Asking(PageId) is not { TabId: { } tab } opener
            || app.Device.OnScreen(opener.WindowId) is not { } screen || screen.WorkspaceId != opener.WorkspaceId
            || screen.TabIds.Contains(tab))
            return new(PageId: null);
        var standIn = app.Pages.All.FirstOrDefault(page => page.IsBlankOpenedTab && page.OpenerTabId == tab
            && page.WorkspaceId == opener.WorkspaceId && page.WindowId == opener.WindowId
            && page.TabId is { } shown && screen.TabIds.Contains(shown) && app.Prompts.Asking(page.Id) is not null);
        return new(standIn?.Id);
    }

    #endregion
}
