using CrestCore.Contracts;

namespace CrestCore.Application;

/// One open window as its waiting questions see it: the workspace it is over,
/// the Space it shows and the tabs it shows of it on screen. A question
/// belongs to one window, the one its owner names. That window lists the
/// question while its Space is accessible and the window shows the question's
/// page or Space. A tab's page is shown while the window shows its
/// Space and its content shows the tab, alone or as one card of a split. A
/// Peek's page, which has no tab, is shown while the window hosts it, as
/// `Pages.IsShown` reads it. A Quick Window with a frame of its own lists what
/// its page asks, and the browser window it opened beside does not. A question that belongs to the
/// window, such as a download's or a review begun from Settings, is shown
/// while the window shows its Space. Windows also lists its extension reviews
/// across Spaces and the question from a page that is preparing to close, and
/// `EngineDownloads.Asks` lists what a download asks across Spaces there. Other
/// hidden questions keep waiting and are listed again when the window shows them.
internal sealed class PromptWindow {
    #region Variables

    /// The device whose workspaces hold the window's Spaces.
    private readonly Device device;

    /// The pages the windows host.
    private readonly Pages pages;

    /// The window.
    public Guid Id { get; }

    /// The workspace the window is over.
    private readonly Guid workspaceId;

    /// The Space the window shows.
    private readonly Guid shownSpaceId;

    /// The tabs of that Space the window's content shows.
    private readonly IReadOnlySet<Guid> onScreen;

    /// The page the core is asking before closing, when this platform answers through a window.
    private readonly Guid? preparingPage;

    /// The one page a Quick Window's own frame shows; null for a browser window.
    private readonly Guid? framedPage;

    #endregion

    #region Constructors

    private PromptWindow(Device device, Pages pages, Guid id, Guid workspaceId, Guid shownSpaceId, IReadOnlySet<Guid> onScreen,
        Guid? preparingPage, Guid? framedPage) {
        this.device = device;
        this.pages = pages;
        Id = id;
        this.workspaceId = workspaceId;
        this.shownSpaceId = shownSpaceId;
        this.onScreen = onScreen;
        this.preparingPage = preparingPage;
        this.framedPage = framedPage;
    }

    /// The open window `windowId` names as `app` holds it now, a browser
    /// window or a Quick Window's own frame. Refused with `WindowNotOpen` for
    /// a window that is not open.
    public static PromptWindow Of(CrestApp app, Guid windowId) {
        var preparing = app.Device.Platform.Prompts.AnswersOnlyThroughWindows ? app.ClosePreparations.Underway?.Awaiting : null;
        if (app.Device.OnScreen(windowId) is var (workspace, space, tabs))
            return new(app.Device, app.Pages, windowId, workspace, space, tabs.ToHashSet(), preparing, framedPage: null);
        var page = app.Pages.Framed(windowId) ?? throw new Rejected(new WindowNotOpen(windowId));
        return new(app.Device, app.Pages, windowId, page.WorkspaceId, page.SpaceId, new HashSet<Guid>(), preparing, page.Id);
    }

    #endregion

    #region Actions - Listing

    /// Whether this window lists a question `owner` holds now: it owns the
    /// question and shows the owner's page or, for a question no page owns,
    /// the owner's Space.
    public bool Lists(PromptOwner owner) =>
        Owns(owner) && (owner.IsExtensionReview && device.Platform.ExtensionReviews.ListsAcrossSpaces
            || (owner.PageId is { } pageId ? Shows(pageId) : owner.SpaceId == shownSpaceId));

    /// A close preparation can ask in a page's own window while its tab is hidden.
    public bool Lists(Prompts.Waiting prompt) =>
        prompt.Owner is { } owner && (Lists(owner) || (prompt.AsksToLeavePage && preparingPage is { } pageId
            && owner.PageId == pageId && pages.Hosted(pageId) is { } page && owner.StillHolds(page) && Owns(owner)));

    /// Whether the question belongs to this window in an accessible Space
    /// of its workspace. What a Quick Window's page asks belongs to its frame,
    /// whichever window the page opened beside, and so does what a download
    /// that began on it asks, which names the frame and no page.
    internal bool Owns(PromptOwner owner) =>
        (framedPage is { } framed ? !owner.IsExtensionReview && (owner.PageId == framed || owner.PageId is null && IsReviewWindow(owner))
            : IsReviewWindow(owner) && !IsFramed(owner))
        && Space(owner.SpaceId) is not null;

    /// Whether a Quick Window's own frame shows the page that asked.
    private bool IsFramed(PromptOwner owner) =>
        !owner.IsExtensionReview && owner.PageId is { } pageId && pages.Hosted(pageId) is { QuickWindowFrameId: not null };

    /// Whether a review began in this window over its workspace, even if the Space has since gone.
    internal bool IsReviewWindow(PromptOwner owner) => owner.WindowId == Id && owner.WorkspaceId == workspaceId;

    /// Whether the window shows the page `pageId` names now.
    private bool Shows(Guid pageId) =>
        pageId == framedPage || pages.Hosted(pageId) is { } page && page.WindowId == Id
            && (page.TabId is not { } tabId || page.SpaceId == shownSpaceId && onScreen.Contains(tabId));

    /// The question `promptId` names, which `owner` holds, as this window
    /// routes it, described by `describe` for the page address `address`.
    public RoutedPrompt Route(Guid promptId, PromptOwner owner, string? address, Func<PromptContext, PromptSurface> describe) =>
        new(promptId, Id, owner.SpaceId, owner.PageId, describe(Context(promptId, owner, address)));

    /// What describing the question `promptId` names, which `owner` holds,
    /// reads in this window, for the page address `address`. Its answers go
    /// out from this window.
    public PromptContext Context(Guid promptId, PromptOwner owner, string? address) =>
        new(promptId, owner with { WindowId = Id }, Space(owner.SpaceId)?.Settings.Name ?? "", address, device.Platform);

    /// The Space `spaceId` names while the person may see it in this window's
    /// workspace, or null.
    internal SpaceState? Space(Guid spaceId) =>
        PromptContext.AccessibleSpace(device, workspaceId, spaceId);

    #endregion
}
