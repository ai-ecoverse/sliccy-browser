using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// One of this device's windows and what it shows: the Space on screen, the
/// tab it shows in each Space it has shown (or none), the column shares of the
/// split groups it resized, each Space's recently shown tabs, which choose
/// the tab to show when the shown one is dismissed, and the tabs it opened
/// behind the one it showed, which a dismissal of that tab or of one of them
/// walks through before it returns. The device serializes every call.
internal sealed class Window {
    #region Static Variables

    /// The most items a Space's recent tabs hold, the shown one included.
    internal const int RecentLimit = 5;

    #endregion

    #region Variables

    /// The tab shown in each Space; null when the window shows none there.
    private readonly Dictionary<Guid, Guid?> tabs;
    private readonly Dictionary<Guid, IReadOnlyList<double>> shares;
    private readonly HashSet<Guid> heldUnloaded = [];
    /// Each Space's shown tabs, most recent last. Kept in memory only.
    private readonly Dictionary<Guid, List<Guid>> recent;
    /// The tabs in `recent`, by Space, that no person saw on screen.
    private readonly HashSet<(Guid SpaceId, Guid TabId)> unseen;
    /// The tabs in `recent`, by Space, that another window took over.
    private readonly HashSet<(Guid SpaceId, Guid TabId)> departed;
    /// The tabs the window opened behind the tab it showed, by Space, with
    /// that tab, their opener, or none once their opener closed while the
    /// window had no tab to go back to. Kept in memory only.
    private readonly Dictionary<(Guid SpaceId, Guid TabId), Guid?> openers;
    /// The tabs the window opened without showing them and has not shown
    /// since, each with the tab it was placed after, which never changes, or
    /// none for one placed at an end of the list. One opened in a Space the
    /// window shows no tab in has no opener.
    private readonly Dictionary<(Guid SpaceId, Guid TabId), Guid?> unvisited;
    /// When the window last used each tab in `recent` or `unvisited`, as a
    /// count of its uses: when it last showed the tab in the Space on screen,
    /// opened it behind for the person or their page, or counted it as what
    /// comes next (see `Visit`). A tab it only shows in a Space out of sight
    /// has none, and one in `unvisited` without any is not among the recent
    /// tabs. Kept in memory only.
    private readonly Dictionary<(Guid SpaceId, Guid TabId), long> used;
    private long uses;
    /// The tabs each closed group keeps in the window's sidebar: those the
    /// window showed since it closed. Kept in memory only.
    private readonly Dictionary<Guid, HashSet<Guid>> keptInGroups = [];

    public Guid Id { get; }
    public Guid WorkspaceId { get; }
    /// Whether the window keeps its record in the device store.
    public bool Saved { get; }
    public Guid ShownSpaceId { get; private set; }
    /// The tab the window moved to the Space it shows to show, while it has
    /// shown no other there; null when it went to the Space itself. Kept in
    /// memory only.
    private Guid? cameFor;
    /// Whether the window lays every Space it can show out over its pages, as
    /// the Space manager does. Kept in memory only.
    public bool ShowsSpaceManager { get; private set; }

    /// The sizes that say how many pins its layout has room for, as the
    /// window last reported them; null until it does. Kept in memory only.
    public LayoutEditFacts? RoomFacts { get; private set; }

    /// The tab the window shows in each Space it has shown.
    public IEnumerable<ShownTab> ShownTabs => tabs.Select(entry => new ShownTab(entry.Key, entry.Value));

    #endregion

    #region Constructors

    private Window(Guid id, Guid workspaceId, bool saved, Guid shownSpaceId, Dictionary<Guid, Guid?> tabs,
        Dictionary<Guid, IReadOnlyList<double>> shares, Dictionary<Guid, List<Guid>> recent,
        HashSet<(Guid SpaceId, Guid TabId)> unseen, HashSet<(Guid SpaceId, Guid TabId)> departed,
        Dictionary<(Guid SpaceId, Guid TabId), Guid?> openers, Dictionary<(Guid SpaceId, Guid TabId), Guid?> unvisited,
        Dictionary<(Guid SpaceId, Guid TabId), long> used) {
        Id = id;
        WorkspaceId = workspaceId;
        Saved = saved;
        ShownSpaceId = shownSpaceId;
        this.tabs = tabs;
        this.shares = shares;
        this.recent = recent;
        this.unseen = unseen;
        this.departed = departed;
        this.openers = openers;
        this.unvisited = unvisited;
        this.used = used;
    }

    /// A window that shows what `record` kept.
    public static Window Restoring(SavedWindow record, Guid workspaceId) => new(record.Id, workspaceId, saved: true,
        record.ShownSpaceId, record.Tabs.ToDictionary(tab => tab.SpaceId, tab => tab.TabId),
        record.Shares.ToDictionary(group => group.GroupId, group => group.Shares), [], [], [], [], [], []);

    /// A window that starts as `other` shows, without its split columns.
    public static Window Copying(Window other, Guid id, bool saved) =>
        new(id, other.WorkspaceId, saved, other.ShownSpaceId, new(other.tabs), [], [], [], [], [], [], []);

    /// A window on `session`'s launch Space: its default Space unless that is
    /// being deleted, else the first Space. `legacyTabs` are the tabs an older
    /// release kept in the session, which a window without a record adopts.
    public static Window Launching(Guid id, Guid workspaceId, bool saved, SessionState session,
        IReadOnlyDictionary<Guid, Guid> legacyTabs) {
        var launch = LaunchSpace(session);
        var window = new Window(id, workspaceId, saved, launch?.Id ?? Guid.Empty,
            legacyTabs.Where(entry => session.ViewedSpace(entry.Key) is { } space && Contains(space, entry.Value))
                .ToDictionary(entry => entry.Key, entry => (Guid?)entry.Value), [], [], [], [], [], [], []);
        if (launch is not null) window.ShowSpace(launch);
        return window;
    }

    /// The Space a window without a record opens on over `session`: its
    /// default Space unless that is being deleted, else the first Space, or
    /// none while every Space is going.
    public static SpaceState? LaunchSpace(SessionState session) {
        var available = Showable(session).ToArray();
        return available.FirstOrDefault(space => space.Id == session.DefaultSpaceId) ?? available.FirstOrDefault();
    }

    /// What the window shows over `session`, as the platform reads it: what
    /// it chose to show, the cards its content shows for the tab it shows in
    /// each Space, or will show on entering one, and the commands it cannot
    /// run now, and what is left of the `pinRoom` its layout has for a Space's
    /// pinned tabs. A window over a private workspace keeps nothing, which its
    /// commands read. One that `fallsBack` enters a Space it shows no tab in
    /// on the Space's fallback tab.
    public WindowState State(SessionState session, bool isPrivate, Func<int, PinRoom> pinRoom, bool fallsBack = true) {
        ArgumentNullException.ThrowIfNull(session);
        IReadOnlyList<ShownCards> cards = [.. session.Spaces.OrderBy(candidate => candidate.Id).Select(session.Viewed)
            .Select(candidate => Entered(candidate, fallsBack) is { } tabId ? Published(candidate, tabId) : null)
            .OfType<ShownCards>()];
        var facts = CommandFacts(session, isPrivate, pinRoom);
        return new(Id, WorkspaceId, ShownSpaceId,
            [.. tabs.OrderBy(entry => entry.Key).Select(entry => new ShownTab(entry.Key, entry.Value))],
            [.. shares.OrderBy(entry => entry.Key).Select(entry => new SplitColumnShares(entry.Key, entry.Value))],
            cards, [.. BrowserCommand.All.Where(command => !command.IsAvailable(facts))], ShowsSpaceManager,
            cameFor is not null && cameFor == Tab(ShownSpaceId),
            pinRoom(session.ViewedSpace(ShownSpaceId)?.Tabs.Count(tab => tab.IsPinned) ?? 0).Left);
    }

    /// What the window shows over `session`, a session as the layout draws it,
    /// as the commands judge what they can do: in the Space `spaceId`, or in
    /// the one it shows. `hasRecentTab` says whether it has another recent tab
    /// to go to, which follows which pages are loaded. Without it the window
    /// has one while another tab could have a page, so what it publishes stays
    /// true as pages load. `loaded` holds the tabs whose pages are loaded, for
    /// what a closed folder keeps, and without it every tab counts as loaded
    /// for the same reason.
    public WindowCommandFacts CommandFacts(SessionState session, bool isPrivate, Func<int, PinRoom> pinRoom, Guid? spaceId = null,
        bool? hasRecentTab = null, IReadOnlySet<Guid>? loaded = null) {
        ArgumentNullException.ThrowIfNull(session);
        var spaces = Showable(session).ToArray();
        var space = spaces.FirstOrDefault(candidate => candidate.Id == (spaceId ?? ShownSpaceId));
        var shown = space is not null && Tab(space.Id) is { } tabId ? space.Tabs.FirstOrDefault(tab => tab.Id == tabId) : null;
        var stops = space?.Stops();
        var reached = space is null ? null : StepStops(space, loaded ?? space.Tabs.Select(tab => tab.Id).ToHashSet());
        IReadOnlyList<Guid> cards = space is not null && shown is not null ? Cards(space, shown.Id).TabIds : [];
        var pins = pinRoom(space?.Tabs.Count(tab => tab.IsPinned) ?? 0);
        return new(space?.Id, isPrivate, shown, space?.ArchivedTabs.Count > 0,
            TabCount: stops?.Rows.Count ?? 0,
            StepsToTab: shown is not null && reached?.Step(shown.Id, AdjacentDirection.Next) is not null,
            NumbersReachTab: ShowsSpaceManager || stops?.Tabs.Any(tab => tab != shown?.Id) == true,
            SpaceCount: spaces.Length,
            HasRecentTab: hasRecentTab ?? (space is not null && shown is not null && HoldsOtherPage(session, space, cards)),
            ClearsOtherTabs: space is not null && ClearCurrentTabs.ClearsOthers(space, shown?.Id),
            ClearsTabs: space is not null && ClearCurrentTabs.ClearsAll(space),
            HasSplitCandidate: space is not null && shown is not null && space.SplitCandidate(shown.Id) is not null,
            new SplitRoom(shown is null ? 0 : cards.TakeWhile(card => card != shown.Id).Count(), cards.Count),
            HasOpenFolder: space?.Folders.Any(folder => folder.CollapsesWithAll) == true,
            HasPinnedRoom: pins.Holds(1), pins.Capacity);
    }

    /// Whether `space`, or the rest of its Sub-Space group, holds a tab with a
    /// page beside the `cards` shown.
    private static bool HoldsOtherPage(SessionState session, SpaceState space, IReadOnlyList<Guid> cards) {
        var spaces = session.GroupOf(space.Id) is { SubSpaces.Count: > 0 } group ? group.Members : [space];
        return spaces.Any(member => member.Tabs.Any(tab => !tab.IsStartPage && !cards.Contains(tab.Id)));
    }

    /// The tabs the window's content shows on screen over `session`: the cards
    /// of the Space it shows, or none.
    public IReadOnlyList<Guid> OnScreen(SessionState session) {
        ArgumentNullException.ThrowIfNull(session);
        var space = session.ViewedSpace(ShownSpaceId);
        return space is not null && Tab(space.Id) is { } tabId && Contains(space, tabId) ? Cards(space, tabId).TabIds : [];
    }

    /// The tabs a window's content shows for `shown` in `space`, side by
    /// side: the members of the split its sidebar row shows, in order, or
    /// `shown` alone.
    private static ShownCards Cards(SpaceState space, Guid shown) {
        foreach (var list in space.Sidebar.Lists)
            foreach (var row in list.Rows)
                if (row.Kind.GroupsTabs && row.Members.Contains(shown)) return new(space.Id, [.. row.Members], row.Id);
        return new(space.Id, [shown], null);
    }

    /// The cards `State` publishes for `shown` in `space`, as the Space's
    /// sidebar shows it: with whether Clear Other Tabs has a tab to archive
    /// there, the deck of icons the split they show draws, and the settled
    /// column shares for that split, if any.
    private ShownCards Published(SpaceState space, Guid shown) {
        var cards = Cards(space, shown);
        return cards with {
            ClearsOthers = ClearCurrentTabs.ClearsOthers(space, shown),
            HeldUnloaded = space.Id == ShownSpaceId ? [.. cards.TabIds.Where(heldUnloaded.Contains)] : [],
            Deck = cards.SplitGroupId is null ? [] : ShownCards.Decked(cards.TabIds, shown),
            SettledShares = cards.SplitGroupId is { } groupId
                ? SplitColumnShares.Seeded(shares.GetValueOrDefault(groupId), cards.TabIds.Count)
                : []
        };
    }

    /// A copy a command reads while the device keeps editing the window.
    public Window Snapshot() => new(Id, WorkspaceId, Saved, ShownSpaceId, new(tabs), new(shares),
        recent.ToDictionary(entry => entry.Key, entry => new List<Guid>(entry.Value)), [.. unseen], [.. departed],
        new(openers), new(unvisited), new(used)) { ShowsSpaceManager = ShowsSpaceManager, RoomFacts = RoomFacts, uses = uses, cameFor = cameFor };

    #endregion

    #region Actions - Showing

    /// The tab the window shows in a Space, or null when it shows none there.
    public Guid? Tab(Guid spaceId) => tabs.GetValueOrDefault(spaceId);

    /// Whether the window lays out `spaceId`'s sidebar for a person to work
    /// in over `session`: the Space it shows, or, while it shows the Space
    /// manager, every Space it can show, side by side.
    public bool Presents(SessionState session, Guid spaceId) {
        ArgumentNullException.ThrowIfNull(session);
        if (spaceId == ShownSpaceId) return true;
        return ShowsSpaceManager && Showable(session).Any(space => space.Id == spaceId);
    }

    /// Lays every Space the window can show out over its pages, or takes them
    /// away, leaving what the window shows as it is.
    public void PresentSpaceManager(bool shows) => ShowsSpaceManager = shows;

    /// Keeps the sizes the window reported for its room.
    public void Measure(LayoutEditFacts facts) => RoomFacts = facts;

    /// The tabs the window showed in `space` and the tabs that await a visit
    /// there (see `AwaitsVisit`), as the items a person switches between,
    /// the shown one first and then the rest in the order the window last
    /// used them, the latest first, up to the limit, and those it only showed
    /// out of sight last. The members of a split are one item, at the place of
    /// the member used last, which the item focuses. A Start Page stays out
    /// unless it is the shown item, and so does an item none of whose pages is
    /// among the `loaded` tabs, unless it awaits a visit, which loads it. A
    /// tab the Space no longer holds drops out. A window that shows no tab in
    /// `space` has none.
    public IReadOnlyList<RecentTabItem> RecentItems(SpaceState space, IReadOnlySet<Guid> loaded) {
        ArgumentNullException.ThrowIfNull(space);
        if (Tab(space.Id) is not { } shown || !Contains(space, shown)) return [];
        List<RecentTabItem> items = [new(space.Id, Cards(space, shown).TabIds, shown)];
        var history = recent.GetValueOrDefault(space.Id) ?? [];
        var candidates = space.Tabs
            .Where(tab => history.Contains(tab.Id) || AwaitsVisit((space.Id, tab.Id)))
            .OrderByDescending(tab => used.GetValueOrDefault((space.Id, tab.Id)))
            .ThenByDescending(tab => history.IndexOf(tab.Id));
        foreach (var tab in candidates) {
            if (items.Count >= RecentLimit) break;
            if (tab.IsStartPage || unseen.Contains((space.Id, tab.Id))
                || departed.Contains((space.Id, tab.Id)) || items.Any(item => item.TabIds.Contains(tab.Id))) continue;
            var cards = Cards(space, tab.Id).TabIds;
            if (cards.Any(loaded.Contains) || AwaitsVisit((space.Id, tab.Id))) items.Add(new(space.Id, cards, tab.Id));
        }
        return items;
    }

    /// What the window switches between across `group`, the Spaces of the
    /// shown Space's Sub-Space group, which share its profile: the shown item
    /// first, as `RecentItems` lists it, then the items of every Space in the
    /// group that are loaded or await a visit, up to the limit: those this
    /// window used first, the latest of them first, then the rest by when any
    /// window used them. A split is one item focusing its page used last; a
    /// Start Page, a tab another window took over and one opened behind that
    /// awaits no visit stay out, and a tab the group's Spaces share, such as a
    /// pinned one, is listed once, in the shown Space when it holds it.
    public IReadOnlyList<RecentTabItem> GroupRecentItems(SpaceState space, IReadOnlyList<SpaceState> group,
        IReadOnlySet<Guid> loaded) {
        ArgumentNullException.ThrowIfNull(space);
        var items = RecentItems(space, loaded);
        if (items.Count == 0) return items;
        var shown = items[0];
        // The shown Space comes first, so an item it shares with another
        // Space of the group keeps its place there.
        var candidates = group.OrderBy(member => member.Id == space.Id ? 0 : 1)
            .SelectMany(member => member.Tabs
                .Where(tab => !tab.IsStartPage && !unseen.Contains((member.Id, tab.Id)) && !IsUncounted((member.Id, tab.Id))
                    && !departed.Contains((member.Id, tab.Id)) && !shown.TabIds.Contains(tab.Id))
                .Select(tab => (Space: member, Tab: tab, Cards: Cards(member, tab.Id).TabIds)))
            .Where(candidate => candidate.Cards.Any(loaded.Contains) || AwaitsVisit((candidate.Space.Id, candidate.Tab.Id)));
        List<(RecentTabItem Item, long Used, DateTimeOffset UsedAnywhere)> others = [];
        foreach (var item in candidates.GroupBy(candidate => candidate.Cards.Min())) {
            var first = item.First();
            var focused = item.Where(candidate => candidate.Space.Id == first.Space.Id)
                .MaxBy(candidate => (used.GetValueOrDefault((first.Space.Id, candidate.Tab.Id)), candidate.Tab.LastActivatedAt));
            others.Add((new(first.Space.Id, first.Cards, focused.Tab.Id),
                item.Max(candidate => used.GetValueOrDefault((candidate.Space.Id, candidate.Tab.Id))), focused.Tab.LastActivatedAt));
        }
        return [shown, .. others.OrderByDescending(other => other.Used).ThenByDescending(other => other.UsedAnywhere)
            .Take(RecentLimit - 1).Select(other => other.Item)];
    }

    /// The Space's tab used last other than the shown one, as an item that
    /// focuses the page of its split used last; never a Start Page, a tab
    /// another window took over, one this window opened behind and has not
    /// shown, which `RecentItems` lists when it counts, one whose split holds
    /// one of `elsewhere`, or one none of whose pages is among the `loaded`
    /// tabs. Null when there is none.
    public RecentTabItem? LastUsed(SpaceState space, IReadOnlySet<Guid> elsewhere, IReadOnlySet<Guid> loaded) {
        ArgumentNullException.ThrowIfNull(space);
        if (Tab(space.Id) is not { } shown) return null;
        var shownItem = Cards(space, shown).TabIds;
        return space.Tabs.Where(tab => !tab.IsStartPage && !shownItem.Contains(tab.Id)
                && !departed.Contains((space.Id, tab.Id)) && !unvisited.ContainsKey((space.Id, tab.Id))
                && !Cards(space, tab.Id).TabIds.Any(elsewhere.Contains) && Cards(space, tab.Id).TabIds.Any(loaded.Contains))
            .MaxBy(tab => tab.LastActivatedAt) is { } last ? new(space.Id, Cards(space, last.Id).TabIds, last.Id) : null;
    }

    /// Shows `space`, on the tab the window showed there while it still
    /// exists, else on the Space's fallback tab, one its sidebar shows.
    /// When `ready` names the tabs that show without loading, hold the
    /// unloaded cards of a focused unloaded tab while the desktop opens
    /// the Space's Start Page.
    public void ShowSpace(SpaceState space, IReadOnlySet<Guid>? ready = null) {
        bool arrives = ShownSpaceId != space.Id;
        if (arrives) cameFor = null;
        ShownSpaceId = space.Id;
        Present(space.Id, Entering(space), arrives);
        if (ready is not null && Tab(space.Id) is { } shown && !ready.Contains(shown))
            heldUnloaded.UnionWith(Cards(space, shown).TabIds.Where(tabId => !ready.Contains(tabId)));
    }

    /// Shows `space`, on the tab the window showed there while it still exists
    /// and is one of `ready`, the tabs that show without loading, else on no
    /// tab, so entering a Space loads nothing.
    public void ShowSpaceWithoutLoading(SpaceState space, IReadOnlySet<Guid> ready) {
        bool arrives = ShownSpaceId != space.Id;
        if (arrives) cameFor = null;
        ShownSpaceId = space.Id;
        Present(space.Id, Left(space) is { } tabId && ready.Contains(tabId) ? tabId : null, arrives);
    }

    /// The tab the window shows in `space`, or, in a Space it doesn't show,
    /// the one it shows on entering it, so a Space that slides in already
    /// shows the page it lands on. The Space it shows keeps what it shows
    /// there, even nothing, and so does every Space unless entering one
    /// `fallsBack`.
    private Guid? Entered(SpaceState space, bool fallsBack) =>
        fallsBack && space.Id != ShownSpaceId ? Entering(space) : Left(space);

    /// The tab the window showed in `space`, while the Space still holds it.
    private Guid? Left(SpaceState space) => Tab(space.Id) is { } tabId && Contains(space, tabId) ? tabId : null;

    /// The tab showing `space` shows: the one the window showed there while
    /// it still exists, else the Space's fallback tab.
    public Guid? Entering(SpaceState space) => Left(space) ?? space.FallbackTab();

    /// Moves the window to `spaceId` and keeps what it shows there, even nothing.
    public void MoveTo(Guid spaceId) => ShownSpaceId = spaceId;

    /// Keeps only the Space the window shows: it shows no tab anywhere until
    /// one is chosen, and keeps no split columns or history.
    public void ForgetTabs() {
        tabs.Clear();
        heldUnloaded.Clear();
        shares.Clear();
        recent.Clear();
        unseen.Clear();
        departed.Clear();
        openers.Clear();
        unvisited.Clear();
        used.Clear();
        keptInGroups.Clear();
    }

    /// Shows `tabId` in its Space, moving the window there when `moves`, or
    /// shows nothing in `spaceId` and leaves the window where it is.
    public void ShowTab(Guid spaceId, Guid? tabId, bool moves) {
        bool arrives = moves && ShownSpaceId != spaceId;
        if (arrives) cameFor = tabId;
        if (moves && tabId is { } activated) {
            ShownSpaceId = spaceId;
            heldUnloaded.Remove(activated);
        }
        if (tabId is { } shown) departed.Remove((spaceId, shown));
        Present(spaceId, tabId, arrives);
    }

    /// Whether the card's page may load: the person did not unload it.
    internal bool MayLoad(Guid tabId) => !heldUnloaded.Contains(tabId);

    /// Holds explicitly unloaded cards until the person reselects them or
    /// leaves the displayed tab or split.
    internal void HoldUnloaded(SpaceState space, IReadOnlySet<Guid> tabIds) {
        if (space.Id != ShownSpaceId || Tab(space.Id) is not { } shown) return;
        heldUnloaded.UnionWith(Cards(space, shown).TabIds.Where(tabIds.Contains));
    }

    internal void RetainHeldCards(SessionState session) {
        if (heldUnloaded.Count == 0) return;
        if (session.ViewedSpace(ShownSpaceId) is { } space && Tab(space.Id) is { } shown && Contains(space, shown))
            heldUnloaded.IntersectWith(Cards(space, shown).TabIds);
        else heldUnloaded.Clear();
    }

    /// Shows `tabId` in `spaceId` for a window that is opening, as `ShowTab`
    /// does, except that what the window had placed on its own there was never
    /// on screen for a person, so the recent tabs leave it out. The history
    /// keeps it, which the dismissal fallback reads.
    public void Adopt(Guid spaceId, Guid? tabId) {
        if (recent.TryGetValue(spaceId, out var history)) unseen.UnionWith(history.Select(placed => (spaceId, placed)));
        ShowTab(spaceId, tabId, moves: false);
    }

    /// Forgets `tabId` in `spaceId` because another window took it over: the
    /// history drops it, and the recent tabs leave it out until the window
    /// shows it again. The window may keep showing it meanwhile.
    public void Depart(Guid spaceId, Guid tabId) {
        if (recent.TryGetValue(spaceId, out var history)) history.Remove(tabId);
        departed.Add((spaceId, tabId));
        openers.Remove((spaceId, tabId));
        unvisited.Remove((spaceId, tabId));
    }

    /// Records that the window opened `tabId` in `spaceId` without showing it,
    /// behind the tab it shows there, its opener, when it shows one. `after`
    /// is the tab it was placed after, or null for one at an end of the list.
    /// When `counts`, as for a tab the person or their page opened, that uses
    /// the tab, which then awaits a visit among the recent tabs.
    public void OpenBehind(Guid spaceId, Guid tabId, Guid? after, bool counts) {
        var opener = Tab(spaceId);
        if (opener == tabId) return;
        unvisited[(spaceId, tabId)] = after;
        if (opener is { } shown) openers[(spaceId, tabId)] = shown;
        if (counts) used[(spaceId, tabId)] = ++uses;
    }

    /// Stops `tabId` awaiting a visit in every Space, since a person put its
    /// page away or it was unloaded before the window showed it. The window
    /// still walks through it as a tab opened behind once its page is back.
    public void PutAway(Guid tabId) {
        foreach (var entry in unvisited.Keys.Where(entry => entry.TabId == tabId)) used.Remove(entry);
    }

    /// Whether `tab` is among the recent tabs before the window ever showed
    /// it: it opened behind for the person or their page, and nothing put its
    /// page away since.
    private bool AwaitsVisit((Guid SpaceId, Guid TabId) tab) => unvisited.ContainsKey(tab) && used.ContainsKey(tab);

    /// Whether the window opened `tab` behind and has not shown it, and the
    /// recent tabs leave it out, as one an agent or an extension opened.
    private bool IsUncounted((Guid SpaceId, Guid TabId) tab) => unvisited.ContainsKey(tab) && !used.ContainsKey(tab);

    /// The tabs `available` holds that the window opened behind `opener` in
    /// `spaceId`, or whose opener closed with no tab to go back to when it is
    /// null, and has not shown since.
    public IReadOnlySet<Guid> UnvisitedBehind(Guid spaceId, Guid? opener, IReadOnlySet<Guid> available) =>
        unvisited.Keys.Where(entry => entry.SpaceId == spaceId && available.Contains(entry.TabId)
            && openers.TryGetValue(entry, out var recorded) && recorded == opener).Select(entry => entry.TabId).ToHashSet();

    /// The tabs the window opened in `spaceId` without showing them, placed after
    /// one of `sources`, and has not shown since. A tab stays placed after its
    /// source once that closes, whichever tab then counts as its opener.
    public IReadOnlySet<Guid> UnvisitedAfter(Guid spaceId, IReadOnlySet<Guid> sources) =>
        unvisited.Where(entry => entry.Key.SpaceId == spaceId && entry.Value is { } source && sources.Contains(source))
            .Select(entry => entry.Key.TabId).ToHashSet();

    /// The tabs `available` holds that the window opened behind the same tab
    /// as `dismissed` and has not shown since, when `returnsTo`, the tab the
    /// window would go back to once `dismissed` leaves `spaceId`, is that
    /// opener, or none for tabs whose opener closed with nothing to go back
    /// to; none otherwise.
    public IReadOnlySet<Guid> UnvisitedSiblings(Guid spaceId, Guid dismissed, Guid? returnsTo, IReadOnlySet<Guid> available) {
        if (!openers.TryGetValue((spaceId, dismissed), out var opener) || returnsTo != opener) return new HashSet<Guid>();
        return UnvisitedBehind(spaceId, opener, available).Where(tabId => tabId != dismissed).ToHashSet();
    }

    /// The tabs the window showed in `spaceId` before the one it shows there,
    /// the latest first; none while it shows no tab there.
    public IReadOnlyList<Guid> ShownBefore(Guid spaceId) =>
        Tab(spaceId) is { } shown && recent.TryGetValue(spaceId, out var history)
            ? [.. Enumerable.Reverse(history).Where(tabId => tabId != shown)] : [];

    /// Counts the tabs the window opened behind `from` in `spaceId` as opened
    /// behind `to` instead, the tab it goes back to once `from` has left and
    /// they have been shown, or none when it has no tab to go back to.
    public void HandOver(Guid spaceId, Guid from, Guid? to) {
        foreach (var (opened, opener) in openers.ToArray())
            if (opened.SpaceId == spaceId && opener == from && opened.TabId != to) openers[opened] = to;
    }

    /// Counts every tab the window's content shows over `session` as shown:
    /// the other sides of the split it shows as well as the tab it focuses,
    /// which stay shown if they later leave the split.
    public void SeeOnScreen(SessionState session) {
        KeepInGroups(session);
        bool returns = false;
        foreach (var tabId in OnScreen(session)) returns |= Visit((ShownSpaceId, tabId));
        if (returns && Tab(ShownSpaceId) is { } shown) used[(ShownSpaceId, shown)] = ++uses;
    }

    /// Keeps what the window shows in the closed group that holds it, and
    /// forgets what a group kept once it opens or goes.
    private void KeepInGroups(SessionState session) {
        var closed = session.Spaces.SelectMany(space => space.Folders).Where(folder => folder.IsGroup && folder.IsCollapsed)
            .Select(folder => folder.Id).ToHashSet();
        foreach (var opened in keptInGroups.Keys.Where(group => !closed.Contains(group)).ToArray()) keptInGroups.Remove(opened);
        if (closed.Count == 0 || session.ViewedSpace(ShownSpaceId) is not { } shown) return;
        var seen = OnScreen(session).ToHashSet();
        foreach (var tab in shown.Tabs) {
            if (tab.FolderId is not { } group || !closed.Contains(group) || !seen.Contains(tab.Id)) continue;
            if (!keptInGroups.TryGetValue(group, out var kept)) keptInGroups[group] = kept = [];
            kept.Add(tab.Id);
        }
    }

    /// The rows of `space` that Next and Previous Tab stop on in the window:
    /// its sidebar's stops, and what its closed folders keep under their rows.
    public SidebarStops StepStops(SpaceState space, IReadOnlySet<Guid> loaded) => space.Stops(folder => KeptUnder(folder, space, loaded));

    /// The tabs of `space` that `folder` keeps in the window's sidebar under
    /// its row while it is closed: a folder every `loaded` one, a group the
    /// loaded ones the window showed since it closed, and either the tab the
    /// window shows.
    private HashSet<Guid> KeptUnder(FolderState folder, SpaceState space, IReadOnlySet<Guid> loaded) {
        IEnumerable<Guid> kept = folder.IsGroup ? (keptInGroups.GetValueOrDefault(folder.Id) ?? []).Where(loaded.Contains) : loaded;
        return Tab(space.Id) is { } shown ? kept.Append(shown).ToHashSet() : kept.ToHashSet();
    }

    /// Counts `tab` as shown. When it awaited a visit, what comes after it
    /// counts as used just before it, so the recent tabs go there next: the
    /// tabs opened behind the same tab that still await one, the latest opened
    /// first, or after the last of them their opener, the page they were all
    /// opened from. A visit in a Space out of sight moves nothing. Answers
    /// whether anything did, and leaves `tab` to be counted after it.
    private bool Visit((Guid SpaceId, Guid TabId) tab) {
        bool awaited = AwaitsVisit(tab);
        unvisited.Remove(tab);
        if (!awaited || tab.SpaceId != ShownSpaceId) return false;
        var opener = openers.GetValueOrDefault(tab);
        List<(Guid SpaceId, Guid TabId)> next = [.. unvisited.Keys.Where(other => other.SpaceId == tab.SpaceId && AwaitsVisit(other)
            && openers.GetValueOrDefault(other) == opener).OrderBy(other => used[other])];
        if (next.Count == 0 && opener is { } page) next.Add((tab.SpaceId, page));
        foreach (var entry in next) used[entry] = ++uses;
        return next.Count > 0;
    }

    /// Applies what a command chose for this window to show next.
    public void Apply(WindowFollowUp followUp) {
        foreach (var (spaceId, tabId, after, counts) in followUp.Behind) OpenBehind(spaceId, tabId, after, counts);
        foreach (var (spaceId, from, to) in followUp.HandedOver) HandOver(spaceId, from, to);
        foreach (var (spaceId, tabId) in followUp.Dismissed)
            if (recent.TryGetValue(spaceId, out var history)) history.Remove(tabId);
        bool arrives = followUp.SpaceId is { } destination && destination != ShownSpaceId;
        if (arrives) {
            cameFor = followUp.ComesForTab;
            if (cameFor is { } wanted) heldUnloaded.Remove(wanted);
        }
        if (followUp.SpaceId is { } space) ShownSpaceId = space;
        foreach (var (spaceId, tabId) in followUp.Tabs) {
            if (tabId is { } shown) departed.Remove((spaceId, shown));
            Present(spaceId, tabId);
        }
        if (arrives) Remember(ShownSpaceId, counts: true);
    }

    /// The tab to show after `dismissed` leaves `space`: the tab the window
    /// showed there before it, while `available` still holds it. The history
    /// forgets `dismissed`, and forgets everything when nothing qualifies.
    public Guid? DismissalFallback(Guid spaceId, Guid dismissed, IReadOnlySet<Guid> available) {
        if (!recent.TryGetValue(spaceId, out var history)) return null;
        history.Remove(dismissed);
        if (history.Count > 0 && available.Contains(history[^1])) return history[^1];
        history.Clear();
        return null;
    }

    /// The tab to show after every one of `dismissed` leaves `space` together:
    /// the latest tab the window showed there before them that `available`
    /// still holds, past any it no longer does. The history forgets all of
    /// them, and forgets everything when nothing qualifies.
    public Guid? DismissalFallback(Guid spaceId, IReadOnlySet<Guid> dismissed, IReadOnlySet<Guid> available) {
        if (!recent.TryGetValue(spaceId, out var history)) return null;
        history.RemoveAll(dismissed.Contains);
        var latest = history.FindLastIndex(available.Contains);
        if (latest >= 0) return history[latest];
        history.Clear();
        return null;
    }

    /// Repairs the window after `session` changed under it: a tab that is gone
    /// shows nothing, a Space that is gone or being deleted gives way to the
    /// first remaining one on its fallback tab, split shares survive only while
    /// their group renders with as many columns, and the history forgets what
    /// is gone.
    public void Repair(SessionState session) => Repair(previous: null, session);

    /// Repairs the window after `session` replaced `previous`: when
    /// `previous` is given, a split group whose membership changed remaps its
    /// resized shares by surviving column ids so joining, leaving and reordered
    /// columns keep their proportions in the same turn; otherwise shares
    /// survive only while their group renders with as many columns. Dissolved
    /// groups lose their stored shares either way.
    public void Repair(SessionState? previous, SessionState session) {
        var spaces = session.Spaces.Select(session.Viewed).ToDictionary(space => space.Id);
        foreach (var (spaceId, tabId) in tabs.ToArray()) {
            if (!spaces.TryGetValue(spaceId, out var space)) tabs.Remove(spaceId);
            else if (tabId is not null && !Contains(space, tabId)) tabs[spaceId] = null;
        }
        if (!Showable(session).Any(space => space.Id == ShownSpaceId) && Showable(session).FirstOrDefault() is { } fallback)
            ShowSpace(fallback);
        foreach (var groupId in shares.Keys.ToArray()) {
            var current = RenderedMembers(session, groupId);
            if (current.Count == 0) {
                shares.Remove(groupId);
                continue;
            }
            if (previous is null) {
                if (current.Count != shares[groupId].Count) shares.Remove(groupId);
                continue;
            }
            var old = RenderedMembers(previous, groupId);
            if (old.Count == 0 || !current.Any(old.Contains)) {
                shares.Remove(groupId);
                continue;
            }
            if (old.SequenceEqual(current)) {
                if (current.Count != shares[groupId].Count) shares.Remove(groupId);
                continue;
            }
            shares[groupId] = new SplitColumnShares(groupId, shares[groupId]).Reordered(old, current).Shares;
        }
        foreach (var (spaceId, history) in recent.ToArray()) {
            if (!spaces.TryGetValue(spaceId, out var space)) recent.Remove(spaceId);
            else history.RemoveAll(tabId => !Contains(space, tabId));
        }
        foreach (var opened in openers.Keys.Union(unvisited.Keys).ToArray())
            if (!spaces.TryGetValue(opened.SpaceId, out var space) || !Contains(space, opened.TabId)) {
                openers.Remove(opened);
                unvisited.Remove(opened);
            }
        foreach (var entry in used.Keys.ToArray())
            if (!unvisited.ContainsKey(entry) && !(recent.TryGetValue(entry.SpaceId, out var kept) && kept.Contains(entry.TabId)))
                used.Remove(entry);
        foreach (var spaceId in tabs.Keys) Remember(spaceId);
    }

    /// Records one split group's column shares, normalized. Answers false for
    /// shares that cannot describe columns.
    public bool Resize(Guid groupId, IReadOnlyList<double> requested) {
        if (SplitColumnShares.Accepted(requested) is not { } normalized) return false;
        shares[groupId] = normalized;
        return true;
    }

    /// The record the device store keeps for this window.
    public SavedWindow Record(long used) => new(Id, ShownSpaceId,
        [.. tabs.Select(entry => new ShownTab(entry.Key, entry.Value))],
        [.. shares.Select(entry => new SplitColumnShares(entry.Key, entry.Value))], used);

    /// Shows `tabId` in `spaceId`, or nothing there. That uses the tab unless
    /// the window showed it there already and does not arrive in the Space
    /// with it. A tab the window goes back to as another closes counts too.
    private void Present(Guid spaceId, Guid? tabId, bool arrives = false) {
        bool counts = arrives || Tab(spaceId) != tabId;
        if (spaceId == ShownSpaceId && tabId != cameFor) cameFor = null;
        tabs[spaceId] = tabId;
        Remember(spaceId, counts);
    }

    /// Keeps the tab the window shows in `spaceId` as the latest of its
    /// history. In the Space on screen that uses the tab when it `counts`, is
    /// new there or was never used; one out of sight is not used until the
    /// window arrives in its Space.
    private void Remember(Guid spaceId, bool counts = false) {
        if (tabs.GetValueOrDefault(spaceId) is not { } tabId) return;
        unseen.Remove((spaceId, tabId));
        Visit((spaceId, tabId));
        if (!recent.TryGetValue(spaceId, out var history)) recent[spaceId] = history = [];
        bool isLatest = history.Count > 0 && history[^1] == tabId;
        if (spaceId == ShownSpaceId && (counts || !isLatest || !used.ContainsKey((spaceId, tabId)))) used[(spaceId, tabId)] = ++uses;
        if (isLatest) return;
        history.Remove(tabId);
        history.Add(tabId);
    }

    #endregion

    #region Actions - Rules

    /// The Spaces a window may show, in the session's order: every one not
    /// being deleted, as its sidebar shows it.
    internal static IEnumerable<SpaceState> Showable(SessionState session) => session.StayingSpaces.Select(session.Viewed);

    private static bool Contains(SpaceState space, Guid? tabId) => tabId is { } id && space.Tabs.Any(tab => tab.Id == id);

    /// The rendered column tab ids of `groupId` in `session` (the first
    /// contiguous run of at least `SplitGroupState.MinimumMembers` tabs), or
    /// empty when the group does not render.
    internal static IReadOnlyList<Guid> RenderedMembers(SessionState session, Guid groupId) {
        foreach (var space in session.Spaces) {
            var members = RenderedMembers(space, groupId);
            if (members.Count > 0) return members;
        }
        return [];
    }

    private static IReadOnlyList<Guid> RenderedMembers(SpaceState space, Guid groupId) {
        int start = space.Tabs.ToList().FindIndex(tab => tab.SplitGroupId == groupId);
        if (start < 0) return [];
        Guid[] members = [.. space.Tabs.Skip(start).TakeWhile(tab => tab.SplitGroupId == groupId).Select(tab => tab.Id)];
        return members.Length >= SplitGroupState.MinimumMembers ? members : [];
    }

    #endregion
}
