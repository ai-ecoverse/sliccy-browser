using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The icon an engine last reported for the document a page shows: the
/// address it was found at and the color the page's theme puts behind it.
/// The image bytes stay with the binding.
internal sealed record PageIcon(string Url, TabIconAccent? Accent);

/// What a page's engine reported at `At` that edits the Space the page lives
/// in, as its sidebar shows it, and the history of the Space that keeps its
/// records. The workspace's session applies each as one revision, or, while a
/// transaction holds the session, once it ends, in the order they arrived.
internal abstract record PageEdit(Guid PageId, Guid SpaceId, DateTimeOffset At) {
    #region Variables

    /// When the edit must be on disk: deferred for what a page says of the
    /// document it already shows, as often as it likes, and sooner for what a
    /// load brings.
    public abstract Durability Durability { get; }

    #endregion

    #region Abstract Methods

    /// The Space after the edit, stamped `now`, which is `At` as the session
    /// stores it, the image it has the page's tab wear and what becomes of the
    /// image kept for the tab's saved page, or null when the tab it edits is
    /// gone.
    public abstract (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now);

    /// What the edit tells readers of `workspaceId` beyond the session's own
    /// changes.
    public abstract IEnumerable<Change> Announced(Guid workspaceId);

    #endregion

    #region Actions - History

    /// `history`, the history of the Space that keeps the page's records, with
    /// what the edit records in it, stamped `now`, or null when it records
    /// nothing there.
    public virtual IReadOnlyList<HistoryEntryState>? Recorded(IReadOnlyList<HistoryEntryState> history, DateTimeOffset now) => null;

    #endregion

    #region Actions - Tabs

    /// The Space with its tab at `index` replaced by `tab`, or the same Space
    /// when the tab did not change. Every recorded navigation copies its
    /// Space's tabs here, once.
    protected static SpaceState Replacing(SpaceState space, int index, BrowserTab tab) {
        var state = tab.State;
        if (state == space.Tabs[index]) return space;
        return space with { Tabs = [.. space.Tabs.Select((existing, position) => position == index ? state : existing)] };
    }

    /// Has `tab` show `url`, titled `title` when the page has one, and answers
    /// what becomes of the image kept for its saved page. A tab leaving its
    /// saved page keeps the image it wears for it, once that page's own icon
    /// had arrived; otherwise the one kept before stays.
    protected static SessionSavedImage? Show(BrowserTab tab, string url, string? title) {
        var wearsSavedPageIcon = tab.State.WearsSavedPageIcon;
        return tab.ObserveAppearance(url, title) && wearsSavedPageIcon
            ? new(tab.Id, TabSavedImageChange.Keep, tab.State.SavedFaviconUrl)
            : null;
    }

    protected static int IndexOf(SpaceState space, Guid tabId) {
        for (var index = 0; index < space.Tabs.Count; index++)
            if (space.Tabs[index].Id == tabId) return index;
        return -1;
    }

    #endregion
}

/// A page's document took effect at `Url`, or, when `SameDocument`, moved
/// there within the document it shows. The page's tab takes the address at
/// once and keeps the title and icon it has until the document finishes. A
/// Start Page that keeps the page behind it stays up until then.
internal sealed record CommittedAddressRecord(Guid PageId, Guid SpaceId, DateTimeOffset At, Guid TabId, string Url,
    bool SameDocument) : PageEdit(PageId, SpaceId, At) {
    #region Variables

    /// A feed moves within its document with every post it shows.
    public override Durability Durability => SameDocument ? Durability.Deferred : Durability.WriteBehind;

    #endregion

    #region Actions - Editing

    public override (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now) {
        var index = IndexOf(space, TabId);
        if (index < 0) return null;
        var tab = BrowserTab.Restore(space.Tabs[index]);
        if (!tab.Content.IsWebPage) return (space, null, null);
        var saved = Show(tab, Url, title: null);
        return (Replacing(space, index, tab), null, saved);
    }

    public override IEnumerable<Change> Announced(Guid workspaceId) => [];

    #endregion
}

/// A page's document finished loading at `Url`, titled `Title`, or, when
/// `SameDocument`, moved there within the document it shows. The page's tab,
/// when it has one, shows the address and title and wears the document's icon
/// when its icon follows the page; the Space's history holds a visit, which
/// takes `VisitId` when the address has no entry yet. Without a `Visit`, an
/// entry the address has takes the title and stays where it is.
internal sealed record NavigationRecord(Guid PageId, Guid SpaceId, DateTimeOffset At, Guid? TabId, string Url, string Title,
    PageIcon? Icon, Guid VisitId, bool SameDocument = false, bool Visit = true) : PageEdit(PageId, SpaceId, At) {
    #region Variables

    /// A feed moves within its document with every post it shows.
    public override Durability Durability => SameDocument ? Durability.Deferred : Durability.WriteBehind;

    #endregion

    #region Actions - Editing

    public override (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now) {
        SessionFaviconUpdate? favicon = null;
        SessionSavedImage? saved = null;
        if (TabId is { } tabId) {
            var index = IndexOf(space, tabId);
            if (index < 0) return null;
            var tab = BrowserTab.Restore(space.Tabs[index]);
            saved = Show(tab, Url, Title);
            // The icon belongs to the document, which now shows this address.
            if (Icon is { } icon && tab.WearPageIcon(Url, icon.Accent)) favicon = new(tabId, Adopts: true, PageId);
            space = Replacing(space, index, tab);
        }
        return (space, favicon, saved);
    }

    /// The history holds the visit, if it is one.
    public override IReadOnlyList<HistoryEntryState>? Recorded(IReadOnlyList<HistoryEntryState> history, DateTimeOffset now) =>
        Visit ? HistoryEntryState.Visit(history, Url, Title, now, VisitId) : HistoryEntryState.Retitle(history, Url, Title);

    public override IEnumerable<Change> Announced(Guid workspaceId) => [new NavigationRecorded(PageId, workspaceId, SpaceId, TabId, Url)];

    #endregion
}

/// A page a Start Page keeps behind it began loading `Url`, which a palette
/// pick on that Start Page chose. The tab, while it still shows no web page,
/// takes the address, titled by its host, so the window shows the page loading.
internal sealed record StartPageAddressRecord(Guid PageId, Guid SpaceId, DateTimeOffset At, Guid TabId, string Url)
    : PageEdit(PageId, SpaceId, At) {
    #region Variables

    /// The person chose the address.
    public override Durability Durability => Durability.WriteBehind;

    #endregion

    #region Actions - Editing

    public override (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now) {
        var index = IndexOf(space, TabId);
        if (index < 0) return null;
        var tab = BrowserTab.Restore(space.Tabs[index]);
        if (tab.Content.IsWebPage || !Uri.TryCreate(Url, UriKind.Absolute, out _)) return (space, null, null);
        tab.ObserveAppearance(Url, new WebAddress(Url).HostTitle);
        tab.BelongToShownAddressIfNone();
        return (Replacing(space, index, tab), null, null);
    }

    public override IEnumerable<Change> Announced(Guid workspaceId) => [];

    #endregion
}

/// A page whose document is recorded at `Url` gave it the title `Title`
/// since. The page's tab, while it still shows that page, takes it, and so
/// does the address's history entry when `Visit`, without another visit.
internal sealed record TitleRecord(Guid PageId, Guid SpaceId, DateTimeOffset At, Guid? TabId, string Url, string Title, bool Visit)
    : PageEdit(PageId, SpaceId, At) {
    #region Variables

    /// A page may count in its title every second.
    public override Durability Durability => Durability.Deferred;

    #endregion

    #region Actions - Editing

    public override (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now) {
        if (TabId is { } tabId) {
            var index = IndexOf(space, tabId);
            if (index < 0) return null;
            var tab = BrowserTab.Restore(space.Tabs[index]);
            // The tab may have been sent to another address since.
            if (tab.Url is { } shown && new WebAddress(shown).IsSamePage(new WebAddress(Url))) {
                tab.ObserveAppearance(url: null, Title);
                space = Replacing(space, index, tab);
            }
        }
        return (space, null, null);
    }

    /// The address's entry takes the title when `Visit`.
    public override IReadOnlyList<HistoryEntryState>? Recorded(IReadOnlyList<HistoryEntryState> history, DateTimeOffset now) =>
        Visit ? HistoryEntryState.Retitle(history, Url, Title) : null;

    public override IEnumerable<Change> Announced(Guid workspaceId) => [];

    #endregion
}

/// A page stayed on its recorded document at `Url`, titled `Title`, after its
/// tab was sent elsewhere. The tab shows that page again, with its icon where
/// it follows the page. Nobody visited it anew.
internal sealed record StayRecord(Guid PageId, Guid SpaceId, DateTimeOffset At, Guid TabId, string Url, string Title, PageIcon? Icon)
    : PageEdit(PageId, SpaceId, At) {
    #region Variables

    public override Durability Durability => Durability.WriteBehind;

    #endregion

    #region Actions - Editing

    public override (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now) {
        var index = IndexOf(space, TabId);
        if (index < 0) return null;
        var tab = BrowserTab.Restore(space.Tabs[index]);
        tab.StayAt(Url, Title);
        SessionFaviconUpdate? favicon = Icon is { } icon && tab.WearPageIcon(Url, icon.Accent) ? new(TabId, Adopts: true, PageId) : null;
        return (Replacing(space, index, tab), favicon, null);
    }

    public override IEnumerable<Change> Announced(Guid workspaceId) => [];

    #endregion
}

/// A page whose document is recorded reported an icon for it, which its tab
/// wears while it shows that page and its icon follows the page.
internal sealed record IconAdoption(Guid PageId, Guid SpaceId, DateTimeOffset At, Guid TabId, PageIcon Icon)
    : PageEdit(PageId, SpaceId, At) {
    #region Variables

    /// A page may badge its icon as often as it counts in its title.
    public override Durability Durability => Durability.Deferred;

    #endregion

    #region Actions - Editing

    public override (SpaceState Space, SessionFaviconUpdate? Favicon, SessionSavedImage? SavedImage)? Apply(SpaceState space,
        DateTimeOffset now) {
        var index = IndexOf(space, TabId);
        if (index < 0) return null;
        var tab = BrowserTab.Restore(space.Tabs[index]);
        if (tab.Url is not { } shown || !new WebAddress(shown).IsSamePage(new WebAddress(Icon.Url))
            || !tab.WearPageIcon(Icon.Url, Icon.Accent)) return (space, null, null);
        return (Replacing(space, index, tab), new(TabId, Adopts: true, PageId), null);
    }

    public override IEnumerable<Change> Announced(Guid workspaceId) => [];

    #endregion
}
