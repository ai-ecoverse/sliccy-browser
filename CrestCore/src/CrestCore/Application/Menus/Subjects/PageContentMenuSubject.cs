using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// What a page's context menu acts on, read once for one answer or one choice,
/// the page the menu opened on in the window that asked, the web link under
/// the pointer and the text selected there, and, while the window shows the
/// page's tab in its unlocked Space, that Space, which the menu's link rows
/// open in.
internal sealed class PageContentMenuSubject {
    #region Variables

    /// The app the menu reads.
    internal CrestApp App { get; }

    /// The page the menu opened on.
    internal Page Page { get; }

    /// The window that asked, while it is open.
    internal Guid? WindowId { get; }

    /// The link under the pointer when it is one Crest opens from a page, a
    /// web link; otherwise null.
    internal string? Link { get; }

    /// The text selected on the page, as the page reported it; null when
    /// none or only blank text is.
    internal string? Selection { get; }

    /// The page's Space while the window shows the page's tab in it unlocked,
    /// which the menu's link and selection rows open in; otherwise null.
    internal MenuSpace? Space { get; }

    internal DevicePlatform Platform => App.Device.Platform;

    /// Whether the page shows in a tab, rather than in a Quick Window or Peek.
    internal bool HasTab => Page.TabId is not null;

    /// Whether the link's rows open it in tabs, of this Space or another,
    /// rather than beside the page.
    internal bool OpensLinksInTabs => Platform.Pages.OpensMenuLinksInTabs;

    /// The search for `Selection` with the Space's engine, when its results
    /// address is one Crest opens from a page; otherwise null.
    internal SelectionSearchAnswer? Search => Space is { } space && Selection is { } selection
        && new SelectionSearch(space.WorkspaceId, space.Space.Id, selection).Answer(App) is { Url: not null } search
            ? search
            : null;

    /// Whether the link opens in a split with the page's tab, as the session
    /// would take it now; a refusal leaves the row out rather than dimming it.
    internal bool CanSplit => Link is not null && Space is { } space && WindowId is { } windowId && Page.TabId is { } tabId
        && space.Allows(new OpenLinkInSplit(space.WorkspaceId, windowId, space.Space.Id, Guid.NewGuid(), tabId,
            OpenLinkInSplit.ProbeAddress));

    /// The other Spaces the link opens in, in runs that share a group.
    internal IReadOnlyList<IReadOnlyList<SpaceState>> OtherSpaces =>
        Link is not null && Space is { } space ? space.Destinations : [];

    /// The workspace that can commit spelling changes for the device. A
    /// private-only launch can read the stored preference but owns none.
    internal NativeSessionAuthority? SpellingPreferenceOwner {
        get {
            if (!Platform.Pages.SupportsSpellChecking || App.Device.Attached(Page.WorkspaceId) is not { } workspace)
                return null;
            var owner = App.Device.Attached(App.Device.AppPreferenceOwner(workspace));
            return owner is { Kind.KeepsAppPreferences: true } ? owner : null;
        }
    }

    /// Whether the element picker can start on the page: Crest blocks content,
    /// the page's engine blocks it, and the page shows a site on the web.
    internal bool CanBlockElement => App.Device.ContentBlockingLevel.BlocksContent
        && Page.Engine.Supports(EngineCapability.ContentBlocking) && WebAddress(Page.Live.Url) is not null;

    #endregion

    #region Constructors

    private PageContentMenuSubject(CrestApp app, Page page, Guid? windowId, string? link, string? selection, MenuSpace? space) {
        App = app;
        Page = page;
        WindowId = windowId;
        Link = link;
        Selection = selection;
        Space = space;
    }

    #endregion

    #region Actions - Opening

    /// Opens `address` in a new tab of the Space `spaceId` that the window
    /// shows, where the person opens links; in the page's own Space the tab
    /// goes after the page's.
    internal void OpenTab(string address, Guid spaceId, CommandTurn turn) =>
        turn.TryCommit(new OpenTab(Space!.WorkspaceId, WindowId!.Value, spaceId, turn.NextId(),
            new TabContent(address, View: null, Title: null), TabPlacement.Current,
            AfterTabId: spaceId == Space.Space.Id ? Page.TabId : null, Shows: true, TabOpening.Link), announces: true);

    /// Opens the link as a new tab in a split with the page's tab. The tab's
    /// page is one this page opened.
    internal void OpenSplit(CommandTurn turn) {
        var tabId = turn.NextId();
        Page.MenuLinkTab = tabId;
        if (!turn.TryCommit(new OpenLinkInSplit(Space!.WorkspaceId, WindowId!.Value, Space.Space.Id, tabId, Page.TabId!.Value, Link!),
            announces: true))
            Page.MenuLinkTab = null;
    }

    #endregion

    #region Actions - Reading

    /// The menu of the page `pageId` the window `windowId` shows, for the link
    /// `linkUrl` and the selection `selectionText`, while the core hosts the
    /// page; otherwise null.
    internal static PageContentMenuSubject? Of(CrestApp app, Guid? windowId, Guid pageId, string? linkUrl, string? selectionText) {
        if (app.Pages.Hosted(pageId) is not { } page) return null;
        var window = windowId is { } id ? app.Device.OpenWindow(id) : null;
        var space = window is null ? null : ShownSpace(app, window, page);
        if (page.TabId is not null && space is null) return null;
        string? selection = string.IsNullOrWhiteSpace(selectionText) ? null : selectionText;
        return new(app, page, window?.Id, WebAddress(linkUrl), selection, space);
    }

    /// The page's Space when `window` shows the page's tab there, unlocked and
    /// staying; otherwise null.
    private static MenuSpace? ShownSpace(CrestApp app, Window window, Page page) {
        if (page.TabId is not { } tabId || app.Device.OnScreen(window.Id) is not { } shown
            || shown.WorkspaceId != page.WorkspaceId || !shown.TabIds.Contains(tabId))
            return null;
        return MenuSpace.Unlocked(app, page.WorkspaceId, window.Id, shown.SpaceId) is { } space
            && space.Space.ProfileId == page.ProfileId && space.Space.Tabs.Any(tab => tab.Id == tabId) ? space : null;
    }

    /// `address` when it is a web link, HTTP or HTTPS with a host; otherwise
    /// null.
    private static string? WebAddress(string? address) =>
        Uri.TryCreate(address, UriKind.Absolute, out var parsed) && new ExternalWebLink(parsed.Scheme, parsed.Host).IsAccepted
            ? address
            : null;

    #endregion
}
