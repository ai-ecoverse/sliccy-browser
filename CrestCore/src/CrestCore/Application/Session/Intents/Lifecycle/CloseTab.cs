using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Closes a tab the way its section closes one: an open tab is archived, and
/// a saved or pinned tab keeps its place and only puts its page away, back at
/// its saved address when the app's preferences say so for its section.
/// Either way a window that showed the tab never loads another to show next.
/// It shows `ReturnTabId`, as a tab going back past its first page returns
/// to the tab that opened it. Otherwise it shows another card of the split
/// when it closed one, or walks unvisited tabs opened behind an ordinary
/// tab or its opener. It then falls back through the visible tabs it showed
/// before, newest first, also allowing Start Pages, which have no sidebar
/// row. Each candidate must belong to the same Space and show without
/// loading a page. With none left it shows no tab. Putting a page away
/// passes over the tab's split, whose other members would present it again.
/// Refused with `LastStartPage` for the Start Page when it is its Space's
/// only tab, which leaves only the window to close.
public sealed record CloseTab(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId, Guid? ReturnTabId = null)
    : SessionIntent(WorkspaceId) {
    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) => CommitDismissing(app, changes, WindowId);

    #endregion

    #region Actions - Session

    /// A saved or pinned tab keeps its place and only puts its page away.
    internal override TabDismissal Dismissal(NativeSessionAuthority workspace) =>
        workspace.Editable(workspace.Current, SpaceId).Tabs.Any(tab => tab.Id == TabId && tab.Placement.IsDurable)
            ? new(SpaceId, Closing: [], [TabId])
            : new(SpaceId, [TabId], Unloading: []);

    /// Closes the tab the way its section closes one: a saved or pinned tab
    /// puts its page away, and an open tab is archived. A window that showed
    /// the tab shows the one `Fallback` picks among the tabs it shows without
    /// loading a page. A page put away keeps what brings it back unless the
    /// tab returns to its saved address, and the window that asked lets it
    /// go. A tab returning from another page wears its saved page's image
    /// again.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        var edited = workspace.Restoring(space);
        var tab = edited.Tab(TabId);
        var action = TabDismissalAction.Of(tab.Placement, tab.Content.IsStartPage, space.Tabs.Count);
        if (action.ClosesWindow) throw new Rejected(new LastStartPage(tab.Id));
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        var shown = followUp.Window?.Tab(space.Id);
        var group = tab.SplitGroupId;
        var loaded = space.ShownWithoutLoading(turn.Pages?.LoadedTabs(workspace.WorkspaceId, WindowId));
        var cards = space.Tabs.Where(candidate => group is not null && candidate.SplitGroupId == group && candidate.Id != tab.Id)
            .Select(candidate => candidate.Id).Where(loaded.Contains).ToHashSet();
        var ready = loaded.Where(id => id != tab.Id && !(action.KeepsTab && cards.Contains(id))).ToHashSet();
        var fallback = Fallback(followUp, workspace.Drawn(space), ready, action.KeepsTab ? new HashSet<Guid>() : cards, walksOpened: group is null);
        Guid? selected;
        SessionTabEvents? events = null;
        if (action.KeepsTab) {
            var returns = workspace.ClosePolicy(turn.Basis, tab.Placement) == SavedTabClosePolicy.ReturnToSavedUrl
                && (tab.SavedUrl ?? tab.Url) is not null;
            var restoresImage = returns && tab.State.ReturnRestoresImage;
            selected = edited.CloseDurable(tab.Id, shown, fallback, returns);
            events = SessionTabEvents.None with {
                PutAways = [new(WindowId, space.Id, tab.Id, KeepsState: !returns)],
                SavedImages = restoresImage ? [new(tab.Id, TabSavedImageChange.Restore, tab.State.SavedFaviconUrl)] : null
            };
        } else {
            selected = edited.DismissTabs([tab.Id], shown, fallback, turn.Now, ArchiveReason.Closed, ensureSelection: false);
            edited.PruneSplitMetadata();
        }
        followUp.ShowTab(space.Id, selected);
        return new(turn.Basis.Replacing(edited.Capture(space)), SyncStaging.Creation, followUp, events);
    }

    /// The tab a window that showed the closed tab shows next in `space`, as
    /// it draws it, among `ready`, the tabs it shows without loading a page:
    /// `ReturnTabId` when it is
    /// one; else the nearest of `cards`, the other cards of the closed card's
    /// split. When `walksOpened`, it next tries the nearest tab the window
    /// opened behind the closed one and has not shown yet, handing those tabs
    /// to the tab it showed before, or to none. It then tries an unvisited
    /// sibling if the prior tab was their opener. Lastly it tries the latest
    /// visible tab or Start Page it showed before among `ready`. None
    /// otherwise, and for a window that did not show the closed tab.
    private Guid? Fallback(WindowFollowUp followUp, SpaceState space, IReadOnlySet<Guid> ready, IReadOnlySet<Guid> cards,
        bool walksOpened) {
        var history = followUp.ShownBeforeDismissing(space.Id, TabId);
        if (followUp.Window?.Tab(space.Id) != TabId) return null;
        if (ReturnTabId is { } returning && ready.Contains(returning)) return returning;
        var stops = space.Stops();
        if (cards.Count > 0 && stops.Neighbor(TabId, cards) is { } card) return card;

        var visible = stops.Rows.SelectMany(row => row.Members).ToHashSet();
        visible.UnionWith(space.Tabs.Where(tab => tab.IsStartPage).Select(tab => tab.Id));
        var before = history.Where(id => ready.Contains(id) && visible.Contains(id)).Cast<Guid?>().FirstOrDefault();
        if (!walksOpened) return before;

        var held = space.Tabs.Select(tab => tab.Id).ToHashSet();
        var previous = history.Where(held.Contains).Cast<Guid?>().FirstOrDefault();
        if (followUp.UnvisitedBehind(space.Id, TabId, ready) is { Count: > 0 } opened
            && stops.Neighbor(TabId, opened) is { } nearest) {
            followUp.HandOver(space.Id, TabId, previous);
            return nearest;
        }
        if (followUp.UnvisitedSiblings(space.Id, TabId, previous, ready) is { Count: > 0 } siblings
            && stops.Neighbor(TabId, siblings) is { } sibling) return sibling;
        return before;
    }

    #endregion
}
