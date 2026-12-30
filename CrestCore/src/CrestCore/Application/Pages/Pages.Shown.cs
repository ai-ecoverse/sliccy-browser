using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class Pages {
    #region Types

    /// One web page a window shows as a card, and where it shows it.
    private sealed record ShownPage(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId);

    #endregion

    #region Actions - Shown cards

    /// Opens a page for every web page a window shows that has none, restoring
    /// what its tab kept or loading its address. It runs once at the end of
    /// each turn, report and drain, so whatever brought a card on screen, no
    /// interface decides when its page opens. A card the person unloaded stays
    /// unloaded, and none opens once Crest is ending. A platform that keeps its
    /// tabs' pages itself opens them itself.
    internal void OpenShown(CoreTurn turn) {
        if (!device.Platform.Tabs.ManagesTabPageResidency || Engines.Default is null || device.KeepsLoadedTabs) return;
        foreach (var card in device.OpenWindowIds().Where(id => !Reopening.AwaitsLaunch(id)).SelectMany(ShownBy).Where(NeedsPage).ToArray()) {
            try {
                new RestoreTabPage(turn.Ids.Next(), card.WorkspaceId, card.SpaceId, card.TabId, card.WindowId).Apply(this, turn);
            } catch (Rejected) {
                // No engine opens it now, so the card stays without a page.
            }
        }
    }

    private IEnumerable<ShownPage> ShownBy(Guid windowId) {
        if (device.CardsToLoad(windowId) is not { } shown || device.Attached(shown.WorkspaceId) is not { } workspace
            || workspace.IsDeleting(shown.SpaceId) || workspace.Current.ViewedSpace(shown.SpaceId) is not { } space
            || workspace.IsLocked(space)) return [];
        return space.Tabs.Where(tab => tab.Surface.ShowsPage && shown.TabIds.Contains(tab.Id))
            .Select(tab => new ShownPage(shown.WorkspaceId, windowId, space.Id, tab.Id));
    }

    /// Whether no page serves the card yet. Windows that share their pages
    /// show the one another window opened.
    private bool NeedsPage(ShownPage card) =>
        !AwaitsPromotedPage(card.WorkspaceId, card.WindowId, card.TabId)
        && !open.Values.Any(page => page.WorkspaceId == card.WorkspaceId && page.TabId == card.TabId
            && (page.WindowId == card.WindowId || !GoesWithItsWindow(page)));

    #endregion
}
