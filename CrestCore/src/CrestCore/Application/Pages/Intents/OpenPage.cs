using CrestCore.Application;

namespace CrestCore.Contracts;

/// Opens a page for a tab, or for a transient request when `TabId` is null, in
/// a Space of a workspace attached to this device, hosted by an open window.
/// `Transient` says how a page with no tab presents. `OpenerPageId` names the
/// page that opened this one, when one did: a link the person followed from
/// it into a new tab, a Peek or a split. A tab opened from a page's menu
/// (`PageContentMenuAction.SplitView`) has that page as its opener without
/// the host naming it. Such a page opens on its opener's
/// engine, and a new tab's page remembers the tab its opener's page belongs
/// to, which going back from its first entry returns to; any other page opens
/// on the engine chosen for the site its tab shows (`ChooseSiteEngine`) when
/// that engine is registered, and otherwise on the default engine. That
/// engine is asked to create it. Refused when the workspace, Space or window
/// is not there, the Space is locked or being deleted, the window already
/// hosts a page for the tab, or no engine is the default.
public sealed record OpenPage(Guid PageId, Guid WorkspaceId, Guid SpaceId, Guid? TabId, Guid WindowId,
    TransientPresentation? Transient = null, Guid? OpenerPageId = null) : PageIntent {
    #region Actions - Pages

    /// A tab's page restores what the tab's last page kept, when it closed
    /// keeping its state on the same engine at the address the tab shows. It
    /// takes on that page's history too, and the tab that opened it, and opens
    /// on the engine of the entry that history shows, so going back and
    /// forward reach every engine the tab went through. Where the core keeps
    /// tabs' histories on disk, a tab whose last page kept nothing since the
    /// relaunch takes on what its file holds, brought up to the address the tab
    /// shows. A history the platform's own
    /// archive brought back expects the platform to restore that engine's
    /// history. A page that brings back a tab as Crest starts shows again what
    /// the person already visited, so that document is no visit.
    internal override void Apply(Pages pages, CoreTurn turn) => Create(pages, turn, quickWindowFrameId: null);

    internal void Create(Pages pages, CoreTurn turn, Guid? quickWindowFrameId, bool standalone = false) {
        if (pages.IsOpen(PageId)) throw new Rejected(new DuplicatePage(PageId));
        var workspace = pages.Device.Workspace(WorkspaceId);
        if (!standalone) pages.Device.Opened(WindowId);
        if (standalone && pages.Device.Persistent()?.WorkspaceId != WorkspaceId)
            throw new Rejected(new WindowNotOpen(WindowId));
        var space = pages.Hosting(workspace, SpaceId);
        pages.RequireUnowned(WorkspaceId, WindowId, TabId, moving: null);
        var tab = space.Tabs.FirstOrDefault(held => held.Id == TabId);
        var opener = pages.Opener(OpenerPageId ?? pages.TakeMenuOpener(TabId)?.Id, WorkspaceId, space);
        if (TabId is { } reopening && opener is null) pages.Recall(WorkspaceId, space, reopening);
        var history = TabId is { } kept && opener is null ? pages.Kept.TakeHistory(WorkspaceId, space, kept) : null;
        var engine = (history?.History is { Shown: not null, Engine: { } shown } ? pages.Engines.Registered(shown) : null) ?? pages.Opening(space, tab, opener)
            ?? throw new Rejected(new EngineNotRegistered());
        var page = new Page(PageId, engine, space.ProfileId, WorkspaceId, space.Id, TabId, WindowId, Transient,
            openedByPage: opener is not null, openerTabId: TabId is null ? null : opener?.TabId ?? history?.OpenerTabId,
            sourceTabId: opener?.TabId);
        page.QuickWindowFrameId = quickWindowFrameId;
        if (tab is not null && opener is null && (tab.Url ?? tab.SavedUrl) is { } returned && pages.Reopening.Returns(WorkspaceId, WindowId, tab.Id))
            page.Returning(returned);
        pages.Add(page);
        var restore = TabId is { } tabId ? pages.Kept.TakeState(WorkspaceId, space, tabId, engine.Kind) : null;
        if (restore is not null) page.Restoring(restore.Url);
        if (history is { } resumed) page.Resume(resumed.History, restores: restore is not null || resumed.PlatformRestores);
        pages.Histories?.Opened(page);
        turn.Changes.Publish(new PageOpened(page.State));
        turn.Issue(engine, new CreatePage(page.Id, page.ProfileId, workspace.IsPrivateBrowsing, quickWindowFrameId ?? page.WindowId, restore));
    }

    #endregion
}
