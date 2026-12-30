namespace CrestCore.Application;

/// What a session command chose for the window that issued it to show next:
/// the Space to move to, the tab to show in each Space whose shown tab it
/// changed (null to show none), the tabs it dismissed, which that window's
/// history forgets, the tabs it opened behind the one it shows, the tabs
/// whose opener it closed, which it hands to the tab it returns to, and the
/// tabs other windows gave up to it. The device applies it when the command
/// commits; other windows are only repaired.
internal sealed class WindowFollowUp(Window? window) {
    #region Variables

    private readonly Dictionary<Guid, Guid?> tabs = [];
    private readonly Dictionary<Guid, Guid?> chosen = [];
    private readonly List<(Guid SpaceId, Guid TabId)> dismissed = [];
    private readonly List<(Guid SpaceId, Guid TabId, Guid? After, bool Counts)> behind = [];
    private readonly List<(Guid SpaceId, Guid From, Guid? To)> handedOver = [];
    private readonly List<(Guid WindowId, Guid SpaceId, Guid TabId)> departed = [];

    /// The window that issued the command, as the command read it; null for a
    /// command issued without one.
    public Window? Window { get; } = window;

    /// Whether the window goes with what the command copies, moves, joins or
    /// brings back. One that shows the Space manager keeps the Space and the
    /// tab it shows, whichever Space the command acts on.
    public bool Follows => Window?.ShowsSpaceManager != true;

    public Guid? SpaceId { get; private set; }

    /// The tab the command moves the window to `SpaceId` to show: the one it
    /// chose there, or null when it goes to the Space itself.
    public Guid? ComesForTab => SpaceId is { } spaceId ? chosen.GetValueOrDefault(spaceId) : null;

    public IReadOnlyDictionary<Guid, Guid?> Tabs => tabs;
    public IReadOnlyList<(Guid SpaceId, Guid TabId)> Dismissed => dismissed;

    /// The tabs the command opened without showing them, behind the tab the
    /// window shows in their Space, if any, each with the tab it was placed
    /// after, if any, and whether opening it counts as using it; see
    /// `Window.OpenBehind`.
    public IReadOnlyList<(Guid SpaceId, Guid TabId, Guid? After, bool Counts)> Behind => behind;

    /// The tabs the command closed that the window had opened tabs behind,
    /// each with the tab those now count as opened behind, or none; see
    /// `Window.HandOver`.
    public IReadOnlyList<(Guid SpaceId, Guid From, Guid? To)> HandedOver => handedOver;

    /// The tabs another window gave up to the window that issued the command,
    /// which that window's recent tabs forget.
    public IReadOnlyList<(Guid WindowId, Guid SpaceId, Guid TabId)> Departed => departed;

    #endregion

    #region Actions - Choosing

    public WindowFollowUp ShowSpace(Guid spaceId) {
        SpaceId = spaceId;
        return this;
    }

    /// Shows `tabId` in `spaceId`, which is what the window comes for when the
    /// command also moves it there.
    public WindowFollowUp ShowTab(Guid spaceId, Guid? tabId) {
        chosen[spaceId] = tabId;
        return Remember(spaceId, tabId);
    }

    /// Has the window show `tabId` in `spaceId` as the tab it last showed
    /// there, which is not what it goes there for. Nothing changes when it
    /// already shows it, so an unrelated command leaves the window as it was.
    public WindowFollowUp Remember(Guid spaceId, Guid? tabId) {
        if (Window?.Tab(spaceId) == tabId) tabs.Remove(spaceId);
        else tabs[spaceId] = tabId;
        return this;
    }

    /// Records that `tabId` opened in `spaceId` without the window showing it,
    /// placed after the tab `after`, or at an end of the list, and whether
    /// that `counts` as using it.
    public WindowFollowUp OpenBehind(Guid spaceId, Guid tabId, Guid? after, bool counts) {
        behind.Add((spaceId, tabId, after, counts));
        return this;
    }

    /// Records that the tabs the window opened behind `from` count as opened
    /// behind `to`, or behind none, once the command commits; see
    /// `Window.HandOver`.
    public WindowFollowUp HandOver(Guid spaceId, Guid from, Guid? to) {
        handedOver.Add((spaceId, from, to));
        return this;
    }

    public WindowFollowUp Dismiss(Guid spaceId, Guid tabId) {
        dismissed.Add((spaceId, tabId));
        return this;
    }

    /// Records that the window `windowId` gave `tabId` up in `spaceId`, which
    /// stays in the session for the window that issued the command.
    public WindowFollowUp Depart(Guid windowId, Guid spaceId, Guid tabId) {
        departed.Add((windowId, spaceId, tabId));
        return this;
    }

    /// The tab to show in `spaceId` after `tabId` leaves it: see
    /// `Window.DismissalFallback`. Only a window that shows `tabId` there has
    /// one, and the dismissal is remembered for when the command commits.
    public Guid? FallbackAfterDismissing(Guid spaceId, Guid tabId, IReadOnlySet<Guid> available) {
        if (Window is not { } shown || shown.Tab(spaceId) != tabId) return null;
        Dismiss(spaceId, tabId);
        return shown.DismissalFallback(spaceId, tabId, available);
    }

    /// The tabs the window showed in `spaceId` before `tabId`, the latest
    /// first, once `tabId` leaves it: see `Window.ShownBefore`. Only a window
    /// that shows `tabId` there has any, and the dismissal is remembered for
    /// when the command commits.
    public IReadOnlyList<Guid> ShownBeforeDismissing(Guid spaceId, Guid tabId) {
        if (Window is not { } shown || shown.Tab(spaceId) != tabId) return [];
        Dismiss(spaceId, tabId);
        return shown.ShownBefore(spaceId);
    }

    /// The tabs the window opened behind `tabId` and has not shown since: see
    /// `Window.UnvisitedBehind`. None for a command issued without a window.
    public IReadOnlySet<Guid> UnvisitedBehind(Guid spaceId, Guid tabId, IReadOnlySet<Guid> available) =>
        Window?.UnvisitedBehind(spaceId, tabId, available) ?? new HashSet<Guid>();

    /// The tabs the window opened without showing them, placed after one of
    /// `sources`, and has not shown since: see `Window.UnvisitedAfter`. None
    /// for a command issued without a window.
    public IReadOnlySet<Guid> UnvisitedAfter(Guid spaceId, IReadOnlySet<Guid> sources) =>
        Window?.UnvisitedAfter(spaceId, sources) ?? new HashSet<Guid>();

    /// The tabs the window opened behind the same tab as `tabId` and has not
    /// shown since, when it would go back to that tab, `returnsTo`: see
    /// `Window.UnvisitedSiblings`. None for a command issued without a window.
    public IReadOnlySet<Guid> UnvisitedSiblings(Guid spaceId, Guid tabId, Guid? returnsTo, IReadOnlySet<Guid> available) =>
        Window?.UnvisitedSiblings(spaceId, tabId, returnsTo, available) ?? new HashSet<Guid>();

    /// The tab to show in `spaceId` after the tabs `tabIds` leave it together:
    /// see `Window.DismissalFallback`. Only a window that shows one of them
    /// there has one, and every one of them is remembered as dismissed for
    /// when the command commits, so none stays in the window's history.
    public Guid? FallbackAfterDismissing(Guid spaceId, IReadOnlySet<Guid> tabIds, IReadOnlySet<Guid> available) {
        if (Window is not { } shown || shown.Tab(spaceId) is not { } tabId || !tabIds.Contains(tabId)) return null;
        foreach (var id in tabIds) Dismiss(spaceId, id);
        return shown.DismissalFallback(spaceId, tabIds, available);
    }

    #endregion
}
