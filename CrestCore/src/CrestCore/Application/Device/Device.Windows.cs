using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

internal sealed partial class Device {
    #region Actions - Intents

    /// Runs one window intent, publishing what it changed to the turn's changes.
    public void Handle(WindowIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    internal static void Publish(IEnumerable<Change> published, ChangeFeed changes) {
        foreach (var change in published) changes.Publish(change);
    }

    /// Publishes every window that shows something else than was last
    /// published for it. Called with no lock held.
    private void PublishWindows(ChangeFeed changes) {
        NativeSessionAuthority[] sessions;
        lock (gate) sessions = [.. workspaces.Values];
        foreach (var authority in sessions) PublishWindows(authority, authority.Current, changes);
    }

    /// Publishes every window over `workspace` that shows something else in
    /// `session` than was last published for it.
    private void PublishWindows(NativeSessionAuthority workspace, SessionState session, ChangeFeed changes) {
        lock (gate)
            Publish(Changing(open.Values.Where(window => window.WorkspaceId == workspace.WorkspaceId), _ => { }, session), changes);
    }

    /// A page's own report edited the Space that stood as `before`: when a tab
    /// there took a page or lost it, as a Start Page does once the page behind
    /// it starts loading, the windows over `workspace` say again what they can
    /// do. A title or an icon, which pages report often, asks nothing of them.
    /// Called with no lock held.
    internal void PageEdited(NativeSessionAuthority workspace, SpaceState before, ChangeFeed changes) {
        var session = workspace.Current;
        if (session.ViewedSpace(before.Id)?.HoldsPagesOf(before) == false) PublishWindows(workspace, session, changes);
    }

    /// Keeps the affected cards selected while their explicitly unloaded pages go.
    internal void HoldUnloaded(Guid workspaceId, SpaceState space, IReadOnlySet<Guid> tabIds, ChangeFeed changes) {
        var session = Workspace(workspaceId).Current;
        lock (gate)
            Publish(Changing(open.Values.Where(window => window.WorkspaceId == workspaceId),
                window => window.HoldUnloaded(space, tabIds), session), changes);
    }

    /// The page of `tabId` was unloaded, so no window over the workspace that
    /// has not shown the tab yet keeps it among its recent tabs.
    internal void PageUnloaded(Guid workspaceId, Guid tabId) {
        lock (gate)
            foreach (var window in open.Values.Where(window => window.WorkspaceId == workspaceId)) window.PutAway(tabId);
    }

    #endregion

    #region Actions - Queries

    /// The rule that would refuse `intent` in `authority` now, or null when it
    /// would be accepted. The identities a check draws are never used.
    internal static Rejection? Refusal(NativeSessionAuthority authority, SessionIntent intent, DateTimeOffset now, Pages pages) {
        try {
            authority.Check(intent, now, new SystemIdSource(), pages);
            return null;
        } catch (Rejected refused) {
            return refused.Rejection;
        }
    }

    /// The rule that would refuse `intent` in `authority` on `basis` at `now`,
    /// or null when it would be accepted. The identities a check draws are
    /// never used.
    internal static Rejection? Refusal(NativeSessionAuthority authority, SessionState basis, SessionIntent intent,
        DateTimeOffset now, Pages pages) {
        try {
            authority.Check(basis, intent, now, new SystemIdSource(), pages);
            return null;
        } catch (Rejected refused) {
            return refused.Rejection;
        }
    }

    /// Prepares one sidebar lift on a single captured session basis: previews
    /// the picks, releases pinned tabs mixed with other picks in sidebar order,
    /// refuses a pressed released pin with `PinnedTabsDragAlone`, and otherwise
    /// discovers the drop targets for the surviving selection.
    internal PreparedSidebarLift PrepareLift(PrepareSidebarLift request, Pages pages) {
        ArgumentNullException.ThrowIfNull(request);
        ArgumentNullException.ThrowIfNull(pages);
        var window = Opened(request.WindowId);
        var authority = Workspace(request.WorkspaceId);
        SessionState basis;
        SpaceState space;
        try {
            lock (NativeSessionAuthority.Gate) {
                basis = authority.IntentBasis();
                if (authority.IssuingWindow(request.WindowId)?.Presents(basis, request.SpaceId) != true)
                    throw new Rejected(new SelectionChanged());
                space = authority.Editable(basis, request.SpaceId);
            }
        } catch (Rejected refused) {
            SelectedTabs empty = new(new([], [], []), [], [], []);
            return new(empty, [], new(refused.Rejection, [], [], Split: null, [], []));
        }
        var initial = SelectionPreview.Answer(space, request.TabIds, request.FolderIds);
        Guid[] pins = [.. initial.Members.Where(member => member.Placement == TabPlacement.Pinned).Select(member => member.Id)];
        if (pins.Length == 0 || (pins.Length == initial.Members.Count && initial.FolderIds.Count == 0)) {
            return new(initial, [], DropTargets.Discover(this, window, authority, basis, request.WorkspaceId,
                request.WindowId, request.SpaceId, initial.Selection, clock.Now, pages));
        }
        var released = pins.ToHashSet();
        Guid[] remainingTabs = [.. request.TabIds.Where(id => !released.Contains(id))];
        var filtered = SelectionPreview.Answer(space, remainingTabs, request.FolderIds);
        if (released.Contains(request.PressedRowId))
            return new(filtered, pins, new(new PinnedTabsDragAlone(), [], [], Split: null, [], []));
        return new(filtered, pins, DropTargets.Discover(this, window, authority, basis, request.WorkspaceId,
            request.WindowId, request.SpaceId, filtered.Selection, clock.Now, pages));
    }

    #endregion

    #region Actions - Lookup

    /// The open window, or `WindowNotOpen`.
    internal Window Opened(Guid windowId) {
        lock (gate) return open.TryGetValue(windowId, out var window) ? window : throw new Rejected(new WindowNotOpen(windowId));
    }

    /// The open window `windowId` names, or null when no such window is open.
    internal Window? OpenWindow(Guid windowId) {
        lock (gate) return open.GetValueOrDefault(windowId);
    }

    /// The room the window `windowId` over `workspaceId` has beside `held`
    /// pinned tabs: what the layout it shows now holds, at the sizes the
    /// window last reported. One that reported none, or is not open, has room
    /// for every pin a Space may hold.
    internal PinRoom RoomForPins(Guid workspaceId, Guid? windowId, int held) {
        lock (gate)
            return new(held, windowId is { } id && open.TryGetValue(id, out var window) && window.WorkspaceId == workspaceId
                ? PinCapacity(window, held) : TabPlacement.PinnedCapacity);
    }

    /// What `window` over `workspace` shows in the Space `spaceId`, or in the
    /// one it shows, as the commands judge what they can do, with `pages`
    /// saying which tabs are loaded. Called without the device lock,
    /// as `RecentItems` is.
    internal WindowCommandFacts CommandFacts(Window window, NativeSessionAuthority workspace, Pages pages, Guid? spaceId = null) {
        var session = workspace.Current;
        Guid shown;
        lock (gate) shown = spaceId ?? window.ShownSpaceId;
        bool hasRecentTab = Available(session, shown) is { } space && RecentItems(window, space, pages).Count > 1;
        var drawn = Drawn(session);
        var loaded = pages.LoadedTabs(window.WorkspaceId, window.Id);
        lock (gate) {
            return window.CommandFacts(drawn, workspace.IsPrivateBrowsing, held => new(held, PinCapacity(window, held)), shown, hasRecentTab,
                loaded);
        }
    }

    /// How many pinned tabs the layout has places for in `window`, at the
    /// sizes it last reported, in a Space that has `held`. The caller holds the
    /// device lock.
    private int PinCapacity(Window window, int held) =>
        window.RoomFacts is { } sizes ? ShownLayout().PinsHeld(sizes.In(Platform.LayoutSizes), held) : TabPlacement.PinnedCapacity;

    /// Whether this is the only full browsing window. The Getting Started
    /// guide uses a window in its practice workspace for the in-tab exercise.
    internal bool IsLastBrowsingWindow(Guid windowId) {
        lock (gate) return open.TryGetValue(windowId, out var window) && IsBrowsingWindow(window)
            && !open.Values.Any(other => other.Id != windowId && IsBrowsingWindow(other));
    }

    private bool IsBrowsingWindow(Window window) =>
        workspaces.TryGetValue(window.WorkspaceId, out var workspace) && !workspace.Kind.IsPractice;

    /// What `window` switches between in `space` (see `Window.RecentItems`):
    /// the shown item and the others whose pages `pages` holds loaded or that
    /// show a native view, which has nothing to load, or that await a visit
    /// (see `Window.AwaitsVisit`). While
    /// it has listed no other tab there, as after a launch or in a new window,
    /// the Space's loaded tab used last stands second, a split as one item,
    /// unless another open window shows it. A Space with Sub-Spaces lists the
    /// tabs of its whole group instead (see `Window.GroupRecentItems`),
    /// leaving out its locked Spaces. A locked Space lists nothing, as its
    /// palette offers none of its tabs. Called without the device lock, since
    /// it reads whether the Space is locked.
    internal IReadOnlyList<RecentTabItem> RecentItems(Window window, SpaceState space, Pages pages) {
        var workspace = Workspace(window.WorkspaceId);
        if (workspace.IsLocked(space)) return [];
        var session = workspace.Current;
        IReadOnlyList<SpaceState> group = session.GroupOf(space.Id) is { SubSpaces.Count: > 0 } members
            ? [.. members.Members.Select(member => member.Id == space.Id ? space : Available(session, member.Id))
                .OfType<SpaceState>().Where(member => member.Id == space.Id || !workspace.IsLocked(member))]
            : [space];
        HashSet<Guid> loaded = [.. pages.LoadedTabs(window.WorkspaceId),
            .. group.SelectMany(member => member.Tabs).Where(tab => tab.NativeContent is not null).Select(tab => tab.Id)];
        lock (gate) {
            if (group.Count > 1) return window.GroupRecentItems(space, group, loaded);
            var items = window.RecentItems(space, loaded);
            if (items.Count != 1) return items;
            HashSet<Guid> elsewhere = [.. open.Values.Where(other => other.Id != window.Id)
                .Select(other => other.Tab(space.Id)).OfType<Guid>()];
            return window.LastUsed(space, elsewhere, loaded) is { } last ? [items[0], last] : items;
        }
    }

    /// Where the open window stands in `spaceId`, or in the Space it shows
    /// when that is null: its workspace, that Space, and the tab it shows
    /// there, if any. Null for a window that is not open.
    internal (Guid WorkspaceId, Guid SpaceId, Guid? TabId)? Showing(Guid windowId, Guid? spaceId) {
        lock (gate) {
            if (!open.TryGetValue(windowId, out var window)) return null;
            var shown = spaceId ?? window.ShownSpaceId;
            return (window.WorkspaceId, shown, window.Tab(shown));
        }
    }

    /// The open window over the workspace that returns the person to a tab of
    /// `spaceId`: `hostId`, the window that hosts the tab's page, while it is
    /// open; else one that shows the Space; else any. Null when no window over
    /// the workspace is open, since returning to a tab never opens one.
    internal Guid? ReturnWindow(Guid workspaceId, Guid spaceId, Guid hostId) {
        lock (gate) {
            var windows = open.Values.Where(window => window.WorkspaceId == workspaceId).ToArray();
            return (windows.FirstOrDefault(window => window.Id == hostId)
                ?? windows.FirstOrDefault(window => window.ShownSpaceId == spaceId)
                ?? windows.FirstOrDefault())?.Id;
        }
    }

    /// The attached workspace, or `UnknownWorkspace`.
    internal NativeSessionAuthority Workspace(Guid workspaceId) {
        lock (gate)
            return workspaces.TryGetValue(workspaceId, out var authority) ? authority : throw new Rejected(new UnknownWorkspace(workspaceId));
    }

    /// What the open window `windowId` shows on screen: the workspace it is
    /// over, the Space it shows and the cards of that Space it shows; null for
    /// a window that is not open.
    internal (Guid WorkspaceId, Guid SpaceId, IReadOnlyList<Guid> TabIds)? OnScreen(Guid windowId) {
        Guid workspaceId;
        lock (gate) {
            if (!open.TryGetValue(windowId, out var window)) return null;
            workspaceId = window.WorkspaceId;
        }
        // The session is read outside the device lock, as the windows' rules read it.
        var session = Attached(workspaceId)?.Current;
        lock (gate) {
            if (!open.TryGetValue(windowId, out var window)) return null;
            return (window.WorkspaceId, window.ShownSpaceId, session is null ? [] : window.OnScreen(session));
        }
    }

    /// The windows open on this device.
    internal IReadOnlyList<Guid> OpenWindowIds() {
        lock (gate) return [.. open.Keys];
    }

    /// The cards the open window `windowId` shows whose pages may load: all of
    /// them but those the person unloaded; null for a window that is not open.
    internal (Guid WorkspaceId, Guid SpaceId, IReadOnlyList<Guid> TabIds)? CardsToLoad(Guid windowId) {
        if (OnScreen(windowId) is not { } shown) return null;
        lock (gate) return open.TryGetValue(windowId, out var window)
            ? shown with { TabIds = [.. shown.TabIds.Where(window.MayLoad)] } : null;
    }

    /// The tabs the open windows over the workspace show on screen: the cards
    /// of the Space each one shows.
    internal IReadOnlySet<Guid> OnScreenTabs(Guid workspaceId) {
        // The session is read outside the device lock, as the windows' rules read it.
        if (Attached(workspaceId)?.Current is not { } session) return new HashSet<Guid>();
        lock (gate)
            return open.Values.Where(window => window.WorkspaceId == workspaceId).SelectMany(window => window.OnScreen(session))
                .ToHashSet();
    }

    /// The windows whose on-screen cards include the tab, including a shared pinned tab.
    internal Guid[] WindowsShowingTab(Guid workspaceId, Guid tabId) {
        if (Attached(workspaceId)?.Current is not { } session) return [];
        lock (gate) return [.. open.Values.Where(window => window.WorkspaceId == workspaceId
            && window.OnScreen(session).Contains(tabId)).Select(window => window.Id)];
    }

    /// The open windows that show a Space of profile `profileId`.
    internal Guid[] WindowsShowingProfile(Guid profileId) {
        // The sessions are read outside the device lock, as the windows' rules read them.
        (Guid Id, Guid SpaceId, NativeSessionAuthority? Workspace)[] shown;
        lock (gate)
            shown = [.. open.Values.Select(window => (window.Id, window.ShownSpaceId, workspaces.GetValueOrDefault(window.WorkspaceId)))];
        return [.. shown.Where(window => window.Workspace?.Current.ViewedSpace(window.SpaceId)?.ProfileId == profileId)
            .Select(window => window.Id)];
    }

    /// Whether a notice may name a file saved with profile `profileId`: a
    /// Space that is not private browses with it, and none that is locked.
    internal bool MayNameFilesOf(Guid profileId) {
        NativeSessionAuthority[] attached;
        lock (gate) attached = [.. workspaces.Values];
        return attached.Any(workspace => !workspace.Kind.IsPrivate
            && workspace.Current.Spaces.Any(space => space.ProfileId == profileId)) && LockedSpace(profileId) is null;
    }

    /// Whether a window over the workspace shows `tabId` of `spaceId` on
    /// screen: the Space is the one it shows, and it shows the tab or another
    /// member of the tab's split.
    internal bool Shows(Guid workspaceId, Guid spaceId, Guid tabId) {
        // The session is read outside the device lock, so the two locks are not nested here.
        NativeSessionAuthority? workspace;
        lock (gate) workspace = workspaces.GetValueOrDefault(workspaceId);
        if (workspace?.Current.ViewedSpace(spaceId) is not { } space) return false;
        var split = space.Tabs.FirstOrDefault(tab => tab.Id == tabId)?.SplitGroupId;
        lock (gate)
            return open.Values.Any(window => window.WorkspaceId == workspaceId && window.ShownSpaceId == spaceId
                && window.Tab(spaceId) is { } shown
                && (shown == tabId || split is not null && space.Tabs.Any(tab => tab.Id == shown && tab.SplitGroupId == split)));
    }

    /// The Space of `profileId` the person may see; see `ShowableSpaceOf`.
    internal Guid? SpaceOf(Guid profileId) => ShowableSpaceOf(profileId)?.SpaceId;

    /// The Space of `profileId` the person may see, with the workspace that
    /// owns it rather than one that borrows it: held by an attached workspace,
    /// not locked and not being deleted. Of the Spaces of a group, which
    /// browse with one profile, it is the one the person used last. Null when
    /// no such Space holds the profile, or Spaces of more than one workspace do.
    internal (Guid WorkspaceId, Guid SpaceId)? ShowableSpaceOf(Guid profileId) {
        KeyValuePair<Guid, NativeSessionAuthority>[] attached;
        lock (gate) attached = [.. workspaces];
        var owners = attached.OrderByDescending(workspace => workspace.Value.Kind.OwnsSpaces)
            .SelectMany(workspace => workspace.Value.Current.Spaces.Where(space => space.ProfileId == profileId)
                .Select(space => (Workspace: workspace, Space: space))).DistinctBy(owner => owner.Space.Id).ToList();
        if (owners.Count == 0 || owners.Any(other => other.Workspace.Key != owners[0].Workspace.Key)) return null;
        var owner = owners[0].Workspace;
        var showable = owners.Select(other => other.Space)
            .Where(space => !owner.Value.IsDeleting(space.Id) && !owner.Value.IsLocked(space)).ToList();
        return showable.Count == 0 ? null : (owner.Key, showable.MaxBy(space => space.LastShownAt)!.Id);
    }

    /// The Spaces of the group that holds `spaceId`, in every attached
    /// workspace, `spaceId` among them.
    internal IReadOnlySet<Guid> GroupMembersOf(Guid spaceId) {
        KeyValuePair<Guid, NativeSessionAuthority>[] attached;
        lock (gate) attached = [.. workspaces];
        var members = new HashSet<Guid> { spaceId };
        foreach (var (_, workspace) in attached)
            if (workspace.Current.GroupOf(spaceId) is { } group) members.UnionWith(group.Members.Select(member => member.Id));
        return members;
    }

    /// Refused with `SpaceLocked` when a locked Space holds profile
    /// `profileId`: what the profile's engines keep is the grant's to reveal
    /// or erase, as the Space's own records are.
    internal void RefuseLockedProfile(Guid profileId) {
        if (ProfileRefusal(profileId) is { } refusal) throw new Rejected(refusal);
    }

    /// `SpaceLocked` for the locked Space that holds profile `profileId`, or
    /// null when none does.
    internal SpaceLocked? ProfileRefusal(Guid profileId) => LockedSpace(profileId) is { } spaceId ? new(spaceId) : null;

    /// The locked Space that holds profile `profileId`, or nil when none does.
    internal Guid? LockedSpace(Guid profileId) {
        KeyValuePair<Guid, NativeSessionAuthority>[] attached;
        lock (gate) attached = [.. workspaces];
        foreach (var (_, workspace) in attached) {
            foreach (var space in workspace.Current.Spaces.Where(space => space.ProfileId == profileId)) {
                if (workspace.IsLocked(space)) return space.Id;
            }
        }
        return null;
    }

    /// The workspaces closing the windows `windowIds` leaves without an open
    /// window, of a kind whose pages go with their windows, so each goes with
    /// its last window, and every page of it with that window.
    internal IReadOnlySet<Guid> EndingWorkspaces(IReadOnlySet<Guid> windowIds) {
        ArgumentNullException.ThrowIfNull(windowIds);
        lock (gate) {
            var ending = open.Values.Where(window => windowIds.Contains(window.Id)).Select(window => window.WorkspaceId).ToHashSet();
            ending.RemoveWhere(workspaceId => workspaces.GetValueOrDefault(workspaceId)?.Kind.SharesPagesAcrossWindows != false
                || open.Values.Any(window => window.WorkspaceId == workspaceId && !windowIds.Contains(window.Id)));
            return ending;
        }
    }

    /// The attached workspace, or null for one that is gone.
    internal NativeSessionAuthority? Attached(Guid workspaceId) {
        lock (gate) return workspaces.GetValueOrDefault(workspaceId);
    }

    /// The workspace the person's own Spaces live in: the session the core
    /// keeps in its file, or in a launch that keeps nothing, the one that keeps
    /// the app's preferences in its place. Null while neither is attached.
    internal (Guid WorkspaceId, NativeSessionAuthority Authority)? Persistent() {
        lock (gate) {
            if (persistentWorkspace is { } kept && workspaces.TryGetValue(kept, out var stored)) return (kept, stored);
            return workspaces.Where(attached => attached.Value.Kind.KeepsAppPreferences)
                .Select(attached => ((Guid, NativeSessionAuthority)?)(attached.Key, attached.Value)).FirstOrDefault();
        }
    }

    /// The Space a window may show: one the session holds that is not being deleted.
    internal static SpaceState? Available(SessionState session, Guid spaceId) =>
        session.PendingDeletion(spaceId) is not null ? null : session.ViewedSpace(spaceId);

    #endregion
}
