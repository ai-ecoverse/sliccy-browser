using CrestCore.Contracts;

namespace CrestCore.Application;

/// What each tab's last page kept when it closed keeping its state, for the
/// tab's next page to take on: the history it held, and the state its engine
/// handed back once it closed. Memory only, never saved or synced; a tab that
/// closes, is archived or loses its Space or workspace loses it.
internal sealed class KeptTabPages {
    #region Types

    /// What one tab's page kept while it lived in `SpaceId`. Its next page
    /// takes the parts separately: the state arrives after the history, and
    /// only the engine that handed it back can restore it.
    private sealed record KeptPage(Guid SpaceId, KeptState? State = null, KeptHistory? History = null);

    private sealed record KeptState(EngineKind Engine, PageRestoreState State);

    /// The history a page held, with that page, whose engines may still hand
    /// back what they kept, or an empty identity for one the tab's archive
    /// brought back across a relaunch, and the tab that opened the tab, which
    /// a relaunch forgets.
    internal sealed record KeptHistory(Guid PageId, PageHistory History, Guid? OpenerTabId) {
        #region Variables

        /// Whether it came from the tab's archive, whose engine history the
        /// platform restores itself.
        internal bool IsArchived => PageId == Guid.Empty;

        #endregion
    }

    #endregion

    #region Static Variables

    /// The most tabs the core keeps this for; past it, the oldest goes.
    private const int MaximumTabs = 64;

    #endregion

    #region Variables

    /// What each tab's page kept, the one that kept something last at the end.
    private readonly OrderedDictionary<(Guid WorkspaceId, Guid TabId), KeptPage> tabs = [];
    /// The pages asked to close keeping their state, until their engine says
    /// they are gone.
    private readonly Dictionary<Guid, (Engine Engine, Guid WorkspaceId, Guid SpaceId, Guid TabId)> closing = [];

    #endregion

    #region Actions - Keeping

    /// Keeps the history of `page`, which its engine is about to be asked to
    /// close, for the tab `tabId` that owns it.
    internal void KeepClosing(Page page, Guid tabId) {
        closing[page.Id] = (page.Engine, page.WorkspaceId, page.SpaceId, tabId);
        page.History.Release();
        Keep((page.WorkspaceId, tabId), page.SpaceId, kept => kept with {
            History = page.History.Shown is null ? null : new(page.Id, page.History, page.OpenerTabId)
        });
    }

    /// The page `pageId` names closed on `engine`, handing back `state`, which
    /// its tab keeps when that engine was asked to close it keeping its state.
    internal void KeepState(Guid pageId, Engine engine, PageRestoreState? state) {
        if (closing.Remove(pageId, out var page) && ReferenceEquals(page.Engine, engine) && state is not null)
            Keep((page.WorkspaceId, page.TabId), page.SpaceId, kept => kept with { State = new(engine.Kind, state) });
    }

    /// Keeps `history`, which the tab's archive kept across a relaunch, unless
    /// the tab holds a history its page kept since.
    internal void KeepArchived(Guid workspaceId, Guid spaceId, Guid tabId, PageHistory history) {
        var key = (workspaceId, tabId);
        if (tabs.TryGetValue(key, out var held) && held.History is not null) return;
        Keep(key, spaceId, kept => kept with { History = new(Guid.Empty, history, OpenerTabId: null) });
    }

    private void Keep((Guid WorkspaceId, Guid TabId) key, Guid spaceId, Func<KeptPage, KeptPage> adding) {
        tabs.Remove(key, out var held);
        Replace(key, adding(held?.SpaceId == spaceId ? held : new(spaceId)));
        while (tabs.Count > MaximumTabs) tabs.RemoveAt(0);
    }

    private void Replace((Guid WorkspaceId, Guid TabId) key, KeptPage kept) {
        if (kept is { State: null, History: null }) tabs.Remove(key);
        else tabs[key] = kept;
    }

    #endregion

    #region Actions - Taking

    /// The state the tab's last page kept, taken once, when the tab still
    /// shows the address it kept and the page opens on the engine that kept
    /// it. What it kept for another address or engine is dropped.
    internal PageRestoreState? TakeState(Guid workspaceId, SpaceState space, Guid tabId, EngineKind engine) {
        var key = (workspaceId, tabId);
        if (!tabs.TryGetValue(key, out var held) || held.State is not { } kept) return null;
        Replace(key, held with { State = null });
        return held.SpaceId == space.Id && kept.Engine == engine && Shows(space, tabId, kept.State.Url) ? kept.State : null;
    }

    /// The history the tab's last page held, taken once, when the tab still
    /// lives in the Space that page did and shows the entry the history
    /// shows. A history for another Space or address is dropped.
    internal KeptHistory? TakeHistory(Guid workspaceId, SpaceState space, Guid tabId) {
        var key = (workspaceId, tabId);
        if (!tabs.TryGetValue(key, out var held) || held.History is not { } kept) return null;
        Replace(key, held with { History = null });
        return held.SpaceId == space.Id && kept.History.Shown is { } shown && Shows(space, tabId, shown.Url) ? kept : null;
    }

    private static bool Shows(SpaceState space, Guid tabId, string address) =>
        space.Tabs.FirstOrDefault(tab => tab.Id == tabId)?.Url is { } url && new WebAddress(url).IsSamePage(new WebAddress(address));

    /// The history the closed page `pageId` names held, with its workspace, or
    /// null when no tab keeps one of it.
    internal (Guid WorkspaceId, PageHistory History)? HistoryOf(Guid pageId) =>
        tabs.FirstOrDefault(tab => tab.Value.History?.PageId == pageId) is { Value.History: { } kept } tab
            ? (tab.Key.WorkspaceId, kept.History) : null;

    #endregion

    #region Actions - Forgetting

    /// Forgets everything the tabs of a workspace that closed kept.
    internal void ForgetWorkspace(Guid workspaceId) {
        foreach (var key in closing.Where(page => page.Value.WorkspaceId == workspaceId).Select(page => page.Key).ToArray())
            closing.Remove(key);
        foreach (var key in tabs.Keys.Where(key => key.WorkspaceId == workspaceId).ToArray()) tabs.Remove(key);
    }

    /// Forgets what each tab kept that `retains`, asked with the tab's
    /// workspace, Space and identity, no longer answers for.
    internal void Prune(Func<Guid, Guid, Guid, bool> retains) {
        foreach (var (key, kept) in tabs.ToArray())
            if (!retains(key.WorkspaceId, kept.SpaceId, key.TabId)) tabs.Remove(key);
    }

    /// Forgets the opener of each tab `isDurable` answers for, asked as
    /// `Prune` asks.
    internal void PruneOpeners(Func<Guid, Guid, Guid, bool> isDurable) {
        foreach (var (key, kept) in tabs.ToArray())
            if (kept.History is { OpenerTabId: not null } history && isDurable(key.WorkspaceId, kept.SpaceId, key.TabId))
                tabs[key] = kept with { History = history with { OpenerTabId = null } };
    }

    #endregion
}
