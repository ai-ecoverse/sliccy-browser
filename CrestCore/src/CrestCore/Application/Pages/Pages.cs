using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The pages this device hosts: which tab or transient request owns each, the
/// window that hosts it, the engine that hosts it and the live state its
/// engine reports. Never saved or synced. The platform decides when a page
/// opens or goes; the core decides whether it may, and on which engine, and
/// asks the engine to create, load and close it. A page that asks to close
/// itself, and one its engine closes on its own authority, close what owns
/// them as the core decides (see `CloseOwner`). A page another page opened
/// runs on its opener's engine, whatever the site's choice: every window,
/// popup, new tab, Peek or split a page opens stays in the engine that page
/// runs in. Any other page opens on the engine chosen for the site its tab
/// shows, when that engine is registered, and on the default engine
/// otherwise. A page moves to another engine when the person asks, when the
/// person asks for an address of a site chosen for another engine, when a
/// page no other page opened heads to such a site, or when the person accepts
/// an offer to try protected media on another engine. A requested move first
/// lets the current document refuse leaving through beforeunload.
///
/// A window hosts one page for a tab. The Mac's windows over one workspace
/// share one runtime store, so a second window shows the page the first opened
/// and never opens its own; each iPad scene keeps pages of its own, so two
/// scenes showing one tab each host a page for it.
///
/// Each page intent and engine report carries its own logic, which reads and
/// changes the pages through the state and rules kept here. A page's report
/// is stamped with the core's `clock`, and a visit it records takes its
/// identity from `ids`. Tabs' histories outlive a relaunch in `historyFolder`,
/// when the device keeps them there.
internal sealed partial class Pages(Device device, Engines engines, IClock clock, IIdSource ids, TabHistoryFolder? historyFolder) {
    #region Static Variables

    private static readonly TimeSpan QuickWindowHandoffLifetime = TimeSpan.FromSeconds(30);

    #endregion

    #region Variables

    private readonly Dictionary<Guid, Page> open = [];

    /// What each Quick Window or Peek page its owner unloaded showed last, by
    /// page, so its window can still keep or archive it. A page is remembered
    /// until the session keeps or archives it, its owner releases it for good
    /// or its workspace closes, so the list holds no more than the transient
    /// windows still open.
    private readonly Dictionary<Guid, TransientPage> unloaded = [];
    /// The tab groups extensions made of the pages, by identity, each shown as
    /// the folder of the same identity, starting from those of the persistent
    /// session the device store kept; see `PageGroup`.
    private readonly Dictionary<Guid, PageGroup> groups =
        device.KeptTabGroups().ToDictionary(record => record.Id, record => new PageGroup(record));

    /// Whether the app is in the background, where nobody sees its windows.
    private bool inBackground;

    /// What each tab's last page kept for its next one.
    internal KeptTabPages Kept { get; } = new();

    /// The files that keep tabs' histories across a relaunch, or null on a
    /// device whose core keeps none there.
    internal TabHistories? Histories { get; } = historyFolder is null ? null : new(historyFolder, device);

    /// The tabs a launch loads again.
    internal TabReopening Reopening { get; } = new(device);

    /// The device whose workspaces and windows the pages belong to, and whose
    /// site choices pick their engines.
    internal Device Device => device;

    /// The engines pages open on.
    internal Engines Engines => engines;

    /// The core's clock, which stamps what a page records.
    internal IClock Clock => clock;

    /// Where what a page records takes its identity.
    internal IIdSource Ids => ids;

    internal DateTimeOffset QuickWindowHandoffDeadline => clock.Now + QuickWindowHandoffLifetime;

    /// Every page the core hosts.
    public IReadOnlyCollection<Page> All => open.Values;

    /// The engines a page is open on.
    public IReadOnlySet<EngineKind> HostingEngines => open.Values.Select(page => page.Engine.Kind).ToHashSet();

    /// Whether the engine new pages open on shows internal pages, such as an
    /// engine's settings.
    public bool OpensInternalPages => engines.Default?.Supports(EngineCapability.InternalPages) == true;

    #endregion

    #region Actions - Messages

    /// Runs one page intent, which publishes what it changed to the turn's
    /// `Changes` and hands the engine commands it causes to its `Issue`.
    public void Handle(PageIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    /// Applies what `engine` saw happen to one of its pages. A report about a
    /// page the core no longer knows, one another engine hosts, or one that
    /// would move a page backwards changes nothing. What the engine shows, a
    /// failure and a commit that ends it change the page's live state, which
    /// is published only when it differs. A finished navigation is recorded
    /// once per document in the Space the page lives in, and an icon reported
    /// for a recorded document goes to the page's tab; either waits while a
    /// transaction holds the workspace's session. A page whose renderer
    /// stopped comes back by the core's crash recovery.
    public void Report(PageEvent report, Engine engine, CoreTurn turn) => report.Apply(this, engine, turn);

    #endregion

    #region Actions - Engines

    /// Moves the page to the entry `entryId` names in its history. Its engine
    /// goes to an entry it holds itself. An entry another engine held takes
    /// the page back to that engine, once the page's before-unload decision
    /// allows it. An entry of the page's own engine that it no longer holds
    /// loads afresh there, as itself. A page its engine does not hold yet
    /// goes nowhere.
    internal void Traverse(Page page, Guid entryId, CoreTurn turn) {
        if (page.Phase != PagePhase.Live) return;
        if (page.History.Holds(entryId)) {
            Update(page, turn.Changes, () => page.Request(entryId));
            page.History.Go(entryId);
            turn.Issue(page.Engine, new GoToHistoryEntry(page.Id, entryId));
        } else if (page.History.Returns(entryId)) {
            turn.Closing.Return(page, entryId, turn);
        } else if (page.History.Reaches(entryId)) {
            LoadAfresh(page, entryId, turn);
        }
    }

    /// Loads the entry `entryId` names afresh on the page's own engine.
    private void LoadAfresh(Page page, Guid entryId, CoreTurn turn) {
        PageHistoryEntry? entry = null;
        Update(page, turn.Changes, () => {
            entry = page.History.Load(entryId);
            page.Request(entryId);
        });
        turn.Issue(page.Engine, new LoadPage(page.Id, entry!.Url, entry.Id));
    }

    /// Takes the page back to the engine that held the entry `entryId` names.
    /// Its engine closes it, keeping its history for the run the page leaves,
    /// and the entry's engine creates it again, restoring the history it kept
    /// and going to the entry, or loading the entry afresh when it kept none.
    /// An entry whose engine this device no longer registers loads afresh on
    /// the page's own engine.
    internal void Return(Page page, Guid entryId, CoreTurn turn) {
        if (page.History.Entry(entryId) is not { } entry) return;
        if (engines.Registered(page.History.EngineOf(entryId)!) is not { } engine) {
            LoadAfresh(page, entryId, turn);
            return;
        }
        var (_, restore, load) = page.History.Return(entryId);
        if (page.Phase.HoldsEnginePage) turn.Issue(page.Engine, new ClosePage(page.Id, KeepsState: true));
        Update(page, turn.Changes, () => page.Return(engine, restore?.Url ?? entry.Url, load?.Id));
        turn.Issue(engine, new CreatePage(page.Id, page.ProfileId, device.Workspace(page.WorkspaceId).IsPrivateBrowsing,
            page.NativeWindowId, restore));
    }

    /// Closes the page on its engine, which hands back its history for the
    /// run the page leaves, and creates it on `engine`, which loads `address`
    /// once it has created it, then publishes the move and why it happened.
    internal void Rehost(Page page, Engine engine, string? address, RehostReason reason, CoreTurn turn) {
        var from = page.Engine;
        if (page.Phase.HoldsEnginePage) turn.Issue(from, new ClosePage(page.Id, KeepsState: true));
        Update(page, turn.Changes, () => page.Rehost(engine, address));
        turn.Issue(engine, new CreatePage(page.Id, page.ProfileId, device.Workspace(page.WorkspaceId).IsPrivateBrowsing,
            page.NativeWindowId, RestoreState: null));
        turn.Changes.Publish(new PageRehosted(page.Id, page.SpaceId, address is null ? null : new WebAddress(address).Origin, from.Kind,
            engine.Kind, reason));
    }

    /// The engine a new page in `space` opens on: its opener's, when another
    /// page opened it, so a page never leaves the engine of the page that
    /// opened it; otherwise the registered engine chosen for the site `tab`
    /// shows, or the default engine. Null when no engine is the default.
    internal Engine? Opening(SpaceState space, TabState? tab, Page? opener) =>
        opener?.Engine ?? Chosen(space, tab) ?? engines.Default;

    /// The page `pageId` names as the opener of a new page in `space` of
    /// `workspaceId`: one the core hosts in that workspace and the Space's
    /// profile. Null for none, or for one the core no longer hosts, which
    /// leaves the new page to the site's choice.
    internal Page? Opener(Guid? pageId, Guid workspaceId, SpaceState space) =>
        pageId is { } id && Hosted(id) is { } opener && opener.WorkspaceId == workspaceId && opener.ProfileId == space.ProfileId
            ? opener
            : null;

    /// The page whose menu the person opened the new tab `tabId` from, which
    /// opens only that tab's first page, or null when none did.
    internal Page? TakeMenuOpener(Guid? tabId) {
        if (tabId is null || open.Values.FirstOrDefault(page => page.MenuLinkTab == tabId) is not { } opener) return null;
        opener.MenuLinkTab = null;
        return opener;
    }

    /// The registered engine chosen for the site `tab` shows, or null when
    /// none is, or for a page without a tab, which opens before it has an
    /// address.
    internal Engine? Chosen(SpaceState space, TabState? tab) => tab?.Url is { } url ? Chosen(space, url) : null;

    /// The registered engine chosen in `space` for the site `url` belongs to,
    /// or null when none is. The person's choice comes first; a protected
    /// video service otherwise opens in an engine that plays its media.
    internal Engine? Chosen(SpaceState space, string url) {
        if (new WebAddress(url).Origin is not { } origin) return null;
        if (device.ChosenEngine(space.Id, origin) is { } kind) return engines.Registered(kind);
        return ProtectedMediaService.Serving(origin) is not null ? engines.PlayingProtectedMedia(except: null) : null;
    }

    #endregion

    #region Actions - Workspaces

    /// A workspace closed: each of its pages is gone at once, and its engine
    /// closes what it still holds afterwards, keeping nothing. What its Quick
    /// Window or Peek pages showed when their owners unloaded them is
    /// forgotten too.
    internal void Drop(Guid workspaceId, CoreTurn turn) {
        foreach (var page in open.Values.Where(page => page.WorkspaceId == workspaceId).ToArray()) {
            open.Remove(page.Id);
            Histories?.Leave(page);
            turn.Changes.Publish(new PageRemoved(page.Id));
            if (page.Phase.HoldsEnginePage) turn.Issue(page.Engine, new ClosePage(page.Id, KeepsState: false));
        }
        foreach (var remembered in unloaded.Values.Where(remembered => remembered.WorkspaceId == workspaceId).ToArray())
            unloaded.Remove(remembered.Id);
        Kept.ForgetWorkspace(workspaceId);
        foreach (var group in groups.Values.Where(group => group.WorkspaceId == workspaceId).ToArray()) {
            if (group.Persists) group.Detach();
            else groups.Remove(group.Id);
        }
    }

    #endregion

    #region Actions - Owners

    /// The placement of a live page in another window over its workspace: one
    /// that already shows its tab, or once the page's own window has closed,
    /// any, which keeps the page loaded for its tab as a tab not on screen.
    /// The host checks this before reparenting and again before publishing.
    internal MovePage ShownPageHandoff(Guid pageId, Guid sourceWindowId, Guid destinationWindowId) {
        var page = Known(pageId);
        if (page.WindowId != sourceWindowId || page.Phase != PagePhase.Live || page.TabId is not { } tabId
            || device.OnScreen(destinationWindowId) is not { } destination
            || destination.WorkspaceId != page.WorkspaceId)
            throw new Rejected(new SelectionChanged());
        bool shows = destination.TabIds.Contains(tabId);
        if (!shows && device.OpenWindow(sourceWindowId) is not null) throw new Rejected(new SelectionChanged());
        return new MovePage(pageId, page.WorkspaceId, shows ? destination.SpaceId : page.SpaceId, tabId, destinationWindowId);
    }

    /// Releases abandoned offers, incomplete moves, and promotions whose
    /// new tab will load the address itself. A stranded page may have popups of its own.
    internal void PruneQuickWindowHandoffs(CoreTurn turn) {
        if (!device.Platform.Pages.TracksOfferedWindowHandoffs) return;
        while (open.Values.FirstOrDefault(page => page.WindowHandoff?.IsStranded(this) == true
            || page.QuickWindowPromotionDeadline <= clock.Now) is { } stranded)
            new ReleasePage(stranded.Id, KeepsState: false).Apply(this, turn);
    }

    /// Closes what owns `page`, as the person closing it would. Its tab closes
    /// the way its section closes one (see `CloseTab`), and the window that
    /// hosts the page returns to `returningTo` while its Space holds that tab
    /// and its page is loaded, or else goes back as `CloseTab` does; whatever
    /// shows a Quick Window's or Peek's page closes, keeping nothing of it. A
    /// tab its Space no longer holds and a Space being deleted have nothing
    /// to close, and a locked Space, or the Start Page as its Space's only
    /// tab, keeps its tab.
    internal void CloseOwner(Page page, CoreTurn turn, Guid? returningTo = null) {
        if (device.Attached(page.WorkspaceId) is not { } workspace) return;
        if (page.TabId is null) {
            if (!workspace.IsDeleting(page.SpaceId) && workspace.Current.Space(page.SpaceId) is not null)
                turn.Changes.Publish(new TransientPageClosed(page.Id, page.WorkspaceId));
            if (page.HasQuickWindowFrame) new ReleasePage(page.Id, KeepsState: false).Apply(this, turn);
            return;
        }
        if (Tab(page) is not { } tab) return;
        var (workspaceId, windowId, spaceId, document) = (page.WorkspaceId, page.WindowId, page.SpaceId, page.Documents);
        void Close(CoreTurn _) {
            if (!ReferenceEquals(Hosted(page.Id), page) || page.WorkspaceId != workspaceId || page.WindowId != windowId
                || page.SpaceId != spaceId || page.TabId != tab.Id || page.Documents != document
                || Tab(page)?.Placement != tab.Placement) return;
            workspace.Handle(new CloseTab(workspaceId, windowId, spaceId, tab.Id, returningTo), clock.Now, ids, this);
        }
        try {
            if (tab.Placement.IsDurable) {
                // The engine already closed or asked the opener. Its Peek still has its own answer.
                turn.Closing.PrepareTabPages(workspace, windowId, () => PeeksPutAway(workspaceId, windowId, spaceId, tab.Id),
                    turn, Close);
            } else {
                Close(turn);
            }
        } catch (Rejected) {
            // The Space is locked, or its only tab is the Start Page.
        }
    }

    #endregion

    #region Actions - Queries

    /// The pages `dismissal` takes when window `windowId` asks for it: a tab
    /// that closes takes its page in every window, one that puts its page away
    /// only a page no other window still shows, and either takes the window's
    /// Peek over a saved or pinned tab.
    internal IEnumerable<Page> Affected(Guid workspaceId, Guid windowId, TabDismissal dismissal) {
        var byTab = open.Values.Where(page => page.WorkspaceId == workspaceId).ToLookup(page => page.TabId);
        return dismissal.Closing.SelectMany(tab => byTab[tab])
            .Concat(dismissal.Closing.Where(tab => Held(workspaceId, dismissal.SpaceId, tab) is { Placement.IsDurable: true })
                .SelectMany(tab => PeeksPutAway(workspaceId, windowId, dismissal.SpaceId, tab)))
            .Concat(dismissal.Unloading.SelectMany(tab => PagesPutAway(workspaceId, windowId, dismissal.SpaceId, tab)));
    }

    /// The live state of the page that shows `tabId` of a workspace in
    /// `windowId`, or in another window of the workspace when that window
    /// hosts none, or null when no page shows the tab.
    public PageLiveState? Showing(Guid workspaceId, Guid windowId, Guid tabId) => PageShowing(workspaceId, windowId, tabId)?.Live;

    /// The tab page of window `windowId` in the profile `profileId` whose menu
    /// the person picked `url` from, on the engine that opened a tab for it,
    /// or null when none did.
    internal Page? PageOfMenuLink(Engine engine, Guid profileId, Guid windowId, string url) =>
        open.Values.FirstOrDefault(page => page.TabId is not null && page.WindowId == windowId && page.ProfileId == profileId
            && ReferenceEquals(page.Engine, engine) && page.PickedMenuLink(url));

    /// The hosted page that shows `tabId` of a workspace in `windowId`, or in
    /// another window of the workspace when that window hosts none, or null
    /// when no page shows the tab.
    internal Page? PageShowing(Guid workspaceId, Guid windowId, Guid tabId) {
        Page? elsewhere = null;
        foreach (var page in open.Values) {
            if (page.WorkspaceId != workspaceId || page.TabId != tabId || !page.Phase.HoldsEnginePage) continue;
            if (page.WindowId == windowId) return page;
            elsewhere ??= page;
        }
        return elsewhere;
    }

    /// The tab's page if no other window still shows it, and the Peek the
    /// issuing window would release with it.
    private IEnumerable<Page> PagesPutAway(Guid workspaceId, Guid windowId, Guid spaceId, Guid tabId) {
        if (PageShowing(workspaceId, windowId, tabId) is { } page &&
            !device.WindowsShowingTab(workspaceId, tabId).Any(window => window != windowId
                && ReferenceEquals(PageShowing(workspaceId, window, tabId), page)))
            yield return page;
        foreach (var peek in PeeksPutAway(workspaceId, windowId, spaceId, tabId))
            yield return peek;
    }

    private IEnumerable<Page> PeeksInWindow(Guid workspaceId, Guid windowId, Guid spaceId) =>
        open.Values.Where(page => page.WorkspaceId == workspaceId && page.WindowId == windowId
            && page.SpaceId == spaceId && page.UnloadsWithTab is not null);

    private IEnumerable<Page> PeeksPutAway(Guid workspaceId, Guid windowId, Guid spaceId, Guid tabId) =>
        PeeksInWindow(workspaceId, windowId, spaceId).Where(page => page.UnloadsWithTab == tabId);

    internal void PutAway(TabPagePutAway putAway, CoreTurn turn) {
        foreach (var page in PagesPutAway(putAway.WorkspaceId, putAway.WindowId, putAway.SpaceId, putAway.TabId).ToArray())
            new ReleasePage(page.Id, KeepsState: page.TabId is not null && putAway.KeepsState).Apply(this, turn);
        // A tab that returns to its saved address starts over there, loaded or not.
        if (!putAway.KeepsState) Histories?.Forget(putAway.TabId);
    }

    internal IEnumerable<Page> PagesUnloaded(Guid workspaceId, Guid spaceId, IReadOnlySet<Guid> tabIds) =>
        open.Values.Where(page => page.WorkspaceId == workspaceId && page.SpaceId == spaceId
            && (page.TabId ?? page.UnloadsWithTab) is { } tabId && tabIds.Contains(tabId));

    internal void UnloadTabs(Guid workspaceId, Guid spaceId, IReadOnlySet<Guid> tabIds, CoreTurn turn) {
        foreach (var page in PagesUnloaded(workspaceId, spaceId, tabIds).ToArray())
            new ReleasePage(page.Id, KeepsState: page.TabId is not null).Apply(this, turn);
    }

    /// Lets go of the pages in `agreed` that a committed `dismissal` leaves
    /// without a tab, and of the Peeks over those tabs, preserving the history
    /// and engine state of those that can be reopened from the Archive. A
    /// platform that keeps its tabs' pages itself hears which tabs closed
    /// instead. The pages of tabs that stay go by `TabPagePutAway` on both.
    internal void LetGo(Guid workspaceId, TabDismissal dismissal, IReadOnlyList<Page> agreed, CoreTurn turn) {
        if (!device.Platform.Tabs.ManagesTabPageResidency) {
            if (dismissal.Closing.Count > 0) turn.Changes.Publish(new TabPagesDismissed(workspaceId, dismissal.Closing));
            return;
        }
        var closed = dismissal.Closing.ToHashSet();
        foreach (var page in agreed) {
            if ((page.TabId ?? page.UnloadsWithTab) is not { } tabId || !closed.Contains(tabId)
                || Held(workspaceId, dismissal.SpaceId, tabId) is not null) continue;
            new ReleasePage(page.Id, KeepsState: page.TabId is not null && IsArchived(workspaceId, page.SpaceId, tabId))
                .Apply(this, turn);
        }
    }

    #endregion

    #region Actions - Reports

    /// The app went to the background or came back from it, which brings back
    /// the pages it shows whose renderers stopped meanwhile.
    internal void FollowApp(bool inBackground, CoreTurn turn) {
        if (this.inBackground == inBackground) return;
        this.inBackground = inBackground;
        if (inBackground) return;
        foreach (var page in open.Values) page.ReturnFromBackground();
        RecoverShown(turn);
    }

    /// Brings back each page whose renderer stopped while nobody saw it and
    /// that somebody sees now.
    internal void RecoverShown(CoreTurn turn) {
        foreach (var page in open.Values.Where(page => page.RecoversWhenShown && page.Phase == PagePhase.Live && IsSeen(page))) {
            page.Recover(turn.Now);
            turn.Issue(page.Engine, new RecoverPage(page.Id));
        }
    }

    /// Whether somebody can see the page: a window shows it, and the app isn't
    /// in the background.
    internal bool IsSeen(Page page) => !inBackground && IsShown(page);

    /// Whether a window shows the page: a Quick Window's or Peek's page always,
    /// a tab's page when a window over its workspace shows the tab or a split
    /// it belongs to.
    internal bool IsShown(Page page) => page.TabId is not { } tabId || device.Shows(page.WorkspaceId, page.SpaceId, tabId);

    /// Applies `update` to the page, and publishes the page when that changed
    /// what readers see of it.
    internal void Update(Page page, ChangeFeed changes, Action update) {
        var before = page.State;
        update();
        if (page.State != before) changes.Publish(new PageChanged(page.State));
    }

    internal bool Enter(Page page, PagePhase next, ChangeFeed changes) {
        if (!page.Enter(next)) return false;
        changes.Publish(new PageChanged(page.State));
        return true;
    }

    /// A page kept its document, as the load it was asked for never began. A
    /// tab sent back to its saved address already names that one, so it names
    /// the page it still shows again.
    internal void KeepTab(Page page, ChangeFeed changes) {
        if (page.TakeKeptDocument() is not var (url, title) || Tab(page) is not { NativeContent: null, Url: { } named } tab
            || new WebAddress(named).IsSamePage(new WebAddress(url))) return;
        Edit(page, new StayRecord(page.Id, page.SpaceId, Clock.Now, tab.Id, url, title, page.Icon), changes);
    }

    /// Applies a page's edit to the session of the workspace it lives in, then
    /// has the windows there follow it; a workspace that is gone takes nothing.
    internal void Edit(Page page, PageEdit edit, ChangeFeed changes) {
        if (device.Attached(page.WorkspaceId) is not { } workspace) return;
        var before = workspace.Current.ViewedSpace(edit.SpaceId);
        foreach (var change in workspace.Apply(edit)) changes.Publish(change);
        if (before is not null) device.PageEdited(workspace, before, changes);
    }

    #endregion

    #region Actions - Residency

    /// Stamps each tab's page with whether a window shows it now, and every
    /// page with whether somebody sees it, and ends the Picture in Picture of
    /// every page that may not keep one; see `EndPictureInPicture`.
    internal void Stamp(CoreTurn turn) {
        var shown = new Dictionary<Guid, IReadOnlySet<Guid>>();
        foreach (var page in open.Values) {
            var (isShown, shownAgain) = (true, false);
            if (page.TabId is { } tabId) {
                if (!shown.TryGetValue(page.WorkspaceId, out var tabs)) shown[page.WorkspaceId] = tabs = device.OnScreenTabs(page.WorkspaceId);
                isShown = tabs.Contains(tabId);
                shownAgain = page.Seen(isShown, turn.Now);
            }
            page.Watch(isShown && !inBackground, turn.Now);
            EndPictureInPicture(page, shownAgain, turn);
        }
    }

    /// Asks the page's engine to end the page's Picture in Picture, returning
    /// its video to its place in the page, when a window shows the page again
    /// (`shownAgain`), however the person came back to it and whether the
    /// video left automatically or at their request. It asks whenever this
    /// process may not show the page's Space too: a locked Space, one being
    /// deleted or one that is gone keeps no video on screen, whether a tab, a
    /// Quick Window or a Peek owns the page, so one that floats while its
    /// Space is locked is asked to end each time the core looks.
    internal void EndPictureInPicture(Page page, bool shownAgain, CoreTurn turn) {
        if (!page.ShowsPictureInPicture) return;
        if (Shown(page) is null || shownAgain && (device.PersistentPreferences()
            ?? device.Attached(page.WorkspaceId)?.Current.AppPreferences ?? AppPreferences.Default).RedocksVideoOnFocus)
            turn.Issue(page.Engine, new ExitPictureInPicture(page.Id));
    }

    /// The tabs of `workspaceId` whose page is loaded in some window: one
    /// that holds its engine's page, which the recent tabs list.
    internal IReadOnlySet<Guid> LoadedTabs(Guid workspaceId) =>
        open.Values.Where(page => page.WorkspaceId == workspaceId && page.Phase.HoldsEnginePage).Select(page => page.TabId)
            .OfType<Guid>().ToHashSet();

    /// The tabs of `workspaceId` whose page the window `windowId` shows
    /// without loading one: a loaded page it hosts, or one another of the
    /// workspace's windows hosts where they share their pages.
    internal IReadOnlySet<Guid> LoadedTabs(Guid workspaceId, Guid windowId) =>
        open.Values.Where(page => page.WorkspaceId == workspaceId && page.Phase.HoldsEnginePage
                && (page.WindowId == windowId || !GoesWithItsWindow(page)))
            .Select(page => page.TabId).OfType<Guid>().ToHashSet();

    /// Tabs a batch can put away, including sources whose Peek stayed in this
    /// window after another window put away the source page.
    internal IReadOnlySet<Guid> TabsToPutAway(Guid workspaceId, Guid windowId, Guid spaceId) {
        var loaded = LoadedTabs(workspaceId, windowId);
        if (!device.Platform.Tabs.ManagesTabPageResidency) return loaded;
        return loaded.Concat(PeeksInWindow(workspaceId, windowId, spaceId).Select(page => page.UnloadsWithTab).OfType<Guid>())
            .ToHashSet();
    }

    /// The tabs of `workspaceId` whose pages run media, which stay open and
    /// loaded however long nobody looks at them.
    internal IReadOnlySet<Guid> TabsRunningMedia(Guid workspaceId) =>
        open.Values.Where(page => page.WorkspaceId == workspaceId && page.RunsMedia).Select(page => page.TabId).OfType<Guid>()
            .ToHashSet();

    /// Forgets what a tab kept once both its sidebar and Archive records are gone.
    public void PruneRestoreStates() {
        PrunePaletteLoads();
        Kept.Prune(RetainsTabState);
    }

    /// Forgets the opener of each page, and of each history a closed page
    /// kept, whose tab is saved or pinned now, which closes as its section
    /// keeps it, so going back from its first entry does nothing there.
    public void PruneOpeners(ChangeFeed changes) {
        foreach (var page in open.Values.Where(page => page.OpenerTabId is not null && Tab(page) is { Placement.IsDurable: true }))
            Update(page, changes, page.ForgetOpener);
        Kept.PruneOpeners((workspaceId, spaceId, tabId) => Held(workspaceId, spaceId, tabId) is { Placement.IsDurable: true });
    }

    /// Asks the engine to close the page. A tab's page closed keeping its
    /// state hands back what brings it back, which the tab keeps.
    internal void Close(Page page, bool keepsState, CoreTurn turn) {
        if (keepsState && page.TabId is { } tabId) Kept.KeepClosing(page, tabId);
        turn.Issue(page.Engine, new ClosePage(page.Id, keepsState));
    }

    /// The page `pageId` names closed on `engine`, handing back `state`. When
    /// the core asked that engine to close it keeping its state, its tab
    /// keeps what it handed back for the tab's next page.
    internal void KeepRestoreState(Guid pageId, Engine engine, PageRestoreState? state) {
        Kept.KeepState(pageId, engine, state);
        // A page that left `engine` for another keeps what it handed back for
        // the stretch of its history that engine held.
        var history = Hosted(pageId) is { } page && !ReferenceEquals(page.Engine, engine) ? page.History : Kept.Closed(pageId)?.History;
        history?.Keep(engine.Kind, state);
        if (Kept.Closed(pageId) is { } closed) Histories?.Keep(closed);
    }

    /// The tab `tabId` of `space` takes on `history`, which its archive kept
    /// across a relaunch, for its next page. A tab that has a page, or holds
    /// a history it kept since, keeps that instead.
    internal void KeepArchivedHistory(Guid workspaceId, SpaceState space, Guid tabId, PageHistory history) {
        if (open.Values.Any(page => page.WorkspaceId == workspaceId && page.TabId == tabId)) return;
        Kept.KeepArchived(workspaceId, space.Id, tabId, history);
    }

    /// Has the tab `tabId` of `space` take back what its file kept, before its
    /// next page opens, unless its last page kept something since.
    internal void Recall(Guid workspaceId, SpaceState space, Guid tabId) {
        if (Histories is null || Kept.Holds(workspaceId, tabId)) return;
        if (Histories.Read(workspaceId, space.Id, tabId) is { } stored) Kept.KeepStored(workspaceId, space.Id, tabId, stored);
    }

    /// The history of the page `pageId` names, or of the tab's page it was
    /// until it closed keeping its state, as its tab's archive keeps it. None
    /// for a page of a private workspace, open or closed.
    internal byte[]? ArchivedHistory(Guid pageId) {
        (Guid, PageHistory)? held = Hosted(pageId) is { } page ? (page.WorkspaceId, page.History)
            : Kept.Closed(pageId) is { } closed ? (closed.WorkspaceId, closed.History) : null;
        return held is var (workspaceId, history) && device.Attached(workspaceId) is { IsPrivateBrowsing: false } ? history.Archive() : null;
    }

    /// The tab a page belongs to, as its Space holds it now.
    internal TabState? Tab(Page page) => page.TabId is { } tabId ? Held(page.WorkspaceId, page.SpaceId, tabId) : null;

    /// The Space a page lives in, while its workspace is attached, the Space
    /// is not being deleted and this process may show it; null otherwise.
    internal SpaceState? Shown(Page page) =>
        device.Attached(page.WorkspaceId) is { } workspace && !workspace.IsDeleting(page.SpaceId)
            && workspace.Current.ViewedSpace(page.SpaceId) is { } space && !workspace.IsLocked(space)
            ? space : null;

    /// A tab its Space still holds, in a Space that is not being deleted.
    private TabState? Held(Guid workspaceId, Guid spaceId, Guid tabId) =>
        RetainingSpace(workspaceId, spaceId)?.Tabs.FirstOrDefault(tab => tab.Id == tabId);

    private bool IsArchived(Guid workspaceId, Guid spaceId, Guid tabId) =>
        RetainingSpace(workspaceId, spaceId)?.ArchivedTabs.Any(entry => entry.Tab.Id == tabId) == true;

    private bool RetainsTabState(Guid workspaceId, Guid spaceId, Guid tabId) =>
        RetainingSpace(workspaceId, spaceId) is { } space
        && (space.Tabs.Any(tab => tab.Id == tabId)
            || (device.Platform.Tabs.ManagesTabPageResidency && space.ArchivedTabs.Any(entry => entry.Tab.Id == tabId)));

    private SpaceState? RetainingSpace(Guid workspaceId, Guid spaceId) =>
        device.Attached(workspaceId) is { } workspace && !workspace.IsDeleting(spaceId)
            ? workspace.Current.ViewedSpace(spaceId) : null;

    #endregion

    #region Actions - Tab groups

    /// The tab group `groupId` names while the core follows it, or null.
    internal PageGroup? Group(Guid groupId) => groups.GetValueOrDefault(groupId);

    /// The core follows `group` from now on.
    internal void Follow(PageGroup group) => groups[group.Id] = group;

    /// Asks the engines for what the folders that show their tab groups hold
    /// now, stops following a group whose folder or Space went, and has the
    /// device store keep the persistent session's; see `PageGroup.Reconcile`.
    internal void ReconcileGroups(CoreTurn turn) {
        foreach (var group in groups.Values.ToArray())
            if (!group.Reconcile(turn)) groups.Remove(group.Id);
        device.KeepTabGroups([.. groups.Values.Select(group => group.Record()).OfType<TabGroupRecord>()]);
    }

    #endregion

    #region Actions - Rules

    /// The page `pageId` names while the core hosts it, or null.
    public Page? Hosted(Guid pageId) => open.GetValueOrDefault(pageId);

    /// The page the Quick Window frame `shellWindowId` shows, or null for any other window.
    internal Page? Framed(Guid shellWindowId) => open.Values.FirstOrDefault(page => page.QuickWindowFrameId == shellWindowId);

    /// Whether the core hosts the page `pageId` names.
    internal bool IsOpen(Guid pageId) => open.ContainsKey(pageId);

    /// Whether `page` goes when the window that hosts it closes. The windows
    /// over one workspace share its pages only where both the device and the
    /// workspace's kind let them; a page they share stays for the workspace's
    /// other windows, or its next.
    internal bool GoesWithItsWindow(Page page) => device.Attached(page.WorkspaceId) is not { } workspace
        || !(device.Platform.SharesPagesAcrossWindows && workspace.Kind.SharesPagesAcrossWindows);

    /// The core hosts `page` from now on.
    internal void Add(Page page) {
        page.PublishesSiteControlDocument = device.Platform.PublishesSiteControlDocuments;
        open[page.Id] = page;
    }

    /// The core no longer hosts the page `pageId` names, which it answers, or
    /// null when it hosted no such page.
    internal Page? Remove(Guid pageId) => open.Remove(pageId, out var page) ? page : null;

    /// The page `pageId` names, refused with `UnknownPage` when the core does
    /// not host it.
    internal Page Known(Guid pageId) => open.TryGetValue(pageId, out var page) ? page : throw new Rejected(new UnknownPage(pageId));

    /// The Quick Window or Peek page `pageId` names, as it is or as it was
    /// when its owner unloaded it, or null when this device hosts no such page
    /// and remembers none. An unloaded page cannot move to a tab's window, and
    /// one of a workspace that closed is not remembered.
    public TransientPage? Transient(Guid pageId) => open.TryGetValue(pageId, out var page)
        ? page.TabId is null ? Transient(page) : null
        : unloaded.GetValueOrDefault(pageId);

    /// Whether the core remembers what the Quick Window or Peek page `pageId`
    /// names showed when its owner unloaded it.
    internal bool RemembersUnloaded(Guid pageId) => unloaded.ContainsKey(pageId);

    /// Remembers what a Quick Window or Peek page showed when its owner
    /// unloaded it.
    internal void RememberUnloaded(TransientPage page) => unloaded[page.Id] = page;

    /// Forgets an unloaded Quick Window or Peek page the session kept or
    /// archived, or its owner released for good.
    public void ForgetUnloaded(Guid pageId) => unloaded.Remove(pageId);

    /// What a Quick Window's or Peek's page shows, as its window keeps or
    /// archives it.
    internal TransientPage Transient(Page page) => new(page.Id, page.WorkspaceId, page.SpaceId, page.ProfileId,
        !page.IsStandaloneQuickWindow && page.Engine.Supports(EngineCapability.WorkspaceTransfer), page.Live.Address, page.Live.Title,
        page.Icon);

    /// The Space a page may live in: one the workspace holds, that is not
    /// being deleted, here or in the workspace a borrowed one borrows from, and
    /// that this process may show.
    internal SpaceState Hosting(NativeSessionAuthority workspace, Guid spaceId) {
        var session = workspace.Current;
        var space = session.KnownSpace(spaceId);
        if (workspace.IsDeleting(spaceId)) throw new Rejected(new SpaceBeingDeleted(spaceId));
        if (workspace.IsLocked(space)) throw new Rejected(new SpaceLocked(spaceId));
        return session.Viewed(space);
    }

    /// The Space `page` browses in, as `Hosting` reads it, which keeps the
    /// page's profile. Refused like `Hosting`, and when the Space keeps
    /// another profile.
    internal SpaceState Browsing(Page page) {
        var space = Hosting(device.Workspace(page.WorkspaceId), page.SpaceId);
        return space.ProfileId == page.ProfileId ? space : throw new Rejected(new PageProfileMismatch(page.Id, space.Id));
    }

    /// A window hosts one page for a tab at a time. Whether the workspace holds
    /// the tab is not checked yet: selection can present a tab before the
    /// core's session has it, and an `UnknownTab` rejection arrives with the
    /// session intents.
    internal void RequireUnowned(Guid workspaceId, Guid windowId, Guid? tabId, Page? moving) {
        if (tabId is not { } tab) return;
        if (PageForTab(workspaceId, windowId, tab) is { } owner && owner != moving)
            throw new Rejected(new TabAlreadyHasPage(tab, owner.Id));
    }

    /// The page this window owns for the tab, including a failed view the card can retry.
    internal Page? PageForTab(Guid workspaceId, Guid windowId, Guid tabId) =>
        open.Values.FirstOrDefault(page => page.WorkspaceId == workspaceId && page.WindowId == windowId && page.TabId == tabId);

    /// A transient page the tab has kept, while its native surface travels to the window.
    internal bool AwaitsPromotedPage(Guid workspaceId, Guid windowId, Guid tabId) =>
        open.Values.Any(page => page.WorkspaceId == workspaceId && page.PromotionDestination == (windowId, tabId));

    #endregion
}
