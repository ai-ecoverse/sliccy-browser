using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Commits a palette pick and learns only after the turn accepts it.
/// `Origin`: The frozen source of the pick.
/// `Text`: The typed text that ranked the pick.
/// `Target`: The concrete subject to act on.
/// `Opening`: The opening the person chose.
/// `Remember`: The memory bound to the picked row, when it can learn.
public sealed record CommitPalettePick(PaletteOrigin Origin, string Text, PalettePickTarget Target, PaletteOpening Opening,
    RememberPalettePick? Remember) : TurnIntent {
    #region Actions - Routing

    /// Checks the live source, commits once, then learns in the original Space.
    internal override void Run(CoreTurn turn) {
        var app = turn.App;
        var context = Source(app, turn.Changes);
        if (Remember is { } remember && (remember.Origin != Origin || remember.Text != Text || !Target.AllowsMemory(remember, context)))
            throw new Rejected(new PaletteSourceChanged(Origin.WindowId));
        Target.Apply(this, context);
        Remember?.Record(app.Device, turn.Now);
        app.Device.Committed(this);
    }

    /// The live source. An address picked after its window changed the tab or page it ranked in still has its window
    /// and Space while they stay open and unlocked, as a source that changed. A tab, Space or archived row, a pick
    /// from a palette that opens natively or stands in for a remembered tab, and the pick this device just committed
    /// stay refused, so a repeated Return never opens a second tab. So does an address for a tab that closed, unless
    /// the palette opens a new tab, which never needed the tab it opened over.
    private PaletteCommitContext Source(CrestApp app, ChangeFeed changes) {
        try {
            var (_, workspace, space) = app.Device.PaletteSource(Origin, app.Pages, followsWindow: true, allowsLocked: false);
            return new(app, changes, workspace, space);
        } catch (Rejected refused) when (refused.Rejection is PaletteSourceChanged && Target is PaletteAddressTarget
            && !Origin.Surface.OpensNatively && !app.Device.JustCommitted(this)) {
            var (_, workspace, space) = app.Device.PaletteSpace(Origin, allowsLocked: false);
            if (!Origin.Surface.StartsNewTab && Origin.TabId is { } tab && !space.Tabs.Any(candidate => candidate.Id == tab))
                throw new Rejected(new UnknownTab(tab));
            return new(app, changes, workspace, space, SourceChanged: true);
        }
    }

    #endregion

    #region Actions - Selection

    /// Shows a tab still in the Space where it ranked, and its row in the
    /// sidebar.
    internal void ShowTab(Guid tabId, PaletteCommitContext context) {
        if (!context.Space.Tabs.Any(tab => tab.Id == tabId)) throw new Rejected(new UnknownTab(tabId));
        var app = context.App;
        var turn = new CoreTurn(app, context.Changes);
        new RevealTab(Origin.WindowId, Origin.SpaceId, tabId).Apply(app.Device, turn);
        app.Pages.RecoverShown(turn);
    }

    /// Restores a tab through the session's archive operation.
    internal void Restore(Guid tabId, PaletteCommitContext context) =>
        new RestoreArchivedTab(context.Workspace.WorkspaceId, Origin.WindowId, Origin.SpaceId, tabId).Commit(context.App, context.Changes);

    /// Moves the palette's window to a Space that is still available.
    internal void ShowSpace(Guid spaceId, PaletteCommitContext context) {
        if (Device.Available(context.Workspace.Current, spaceId) is null) throw new Rejected(new UnknownSpace(spaceId));
        var app = context.App;
        var turn = new CoreTurn(app, context.Changes);
        new ShowSpace(Origin.WindowId, spaceId).Apply(app.Device, turn);
        app.Pages.RecoverShown(turn);
    }

    #endregion

    #region Actions - Opening

    /// Uses the selected opening's commit behavior.
    internal void Open(PaletteAddressTarget target, PaletteCommitContext context) => Opening.Apply(this, target, context);

    /// Projects an opening owned by the host.
    internal PaletteNativeOpenMove Native(PaletteAddressTarget target) =>
        new(Origin, target.Address, Opening, Remember, Fallback(target)?.HttpFallback);

    /// Opens through the origin's default navigation path.
    internal void OpenHere(PaletteAddressTarget target, PaletteCommitContext context) {
        if (OpenRouted(target, context, foreground: true)) return;
        if (Origin.Surface.StartsNewTab || Origin.TabId is not { } tabId) {
            OpenNewTabInSource(target, context);
            return;
        }
        var app = context.App;
        var workspaceId = context.Workspace.WorkspaceId;
        if (Origin.Surface.FollowsWindow && app.Pages.PalettePage(Origin, workspaceId) is { } page) {
            LoadInPage(page, target, context);
            return;
        }
        if (app.Pages.PageShowing(workspaceId, Origin.WindowId, tabId) is { } shown) {
            // A window may keep a page behind a Start Page, as iOS always does and the Mac does once it presents
            // the Start Page's card, as after closing a tab; its field loads there. The tab takes the address once
            // the page starts loading it, so the window shows the page loading instead of keeping the Start Page up
            // until the engine reports where the load landed. Taking it in this turn would have the window lay out
            // the page before the engine may start the load, which waits on the same thread.
            // A page another window or Space shows stays there, so the address opens in a new tab of this window.
            if (!Origin.Surface.RequiresStartPage || shown.WindowId != Origin.WindowId || shown.SpaceId != Origin.SpaceId) {
                if (app.Device.JustCommitted(this)) throw new Rejected(new PaletteSourceChanged(Origin.WindowId));
                OpenInNewTab(target, context, shows: true);
                return;
            }
            shown.StartPageAddress = target.Address;
            LoadInPage(shown, target, context);
            return;
        }
        new NavigateTab(workspaceId, Origin.SpaceId, tabId, target.Address) { ReplacesUnhostedPage = true, HoldsAddress = true }
            .Commit(app, context.Changes);
        ArmFallback(target, context, tabId);
    }

    /// Loads the address in a page that already shows the origin's tab.
    private void LoadInPage(Page page, PaletteAddressTarget target, PaletteCommitContext context) {
        var app = context.App;
        Navigate.Load(app.Pages, new CoreTurn(app, context.Changes), page.Id, (provider, internalPages) =>
            AddressResolution.Held(target.Address, internalPages)
            ?? AddressResolution.Loading(target.Address, provider, internalPages), Fallback(target));
        app.PublishEngines(context.Changes.Publish);
    }

    /// Uses the session's foreground path, which can reuse a Start Page.
    internal void OpenNewTab(PaletteAddressTarget target, PaletteCommitContext context) {
        if (!OpenRouted(target, context, foreground: true)) OpenNewTabInSource(target, context);
    }

    private void OpenNewTabInSource(PaletteAddressTarget target, PaletteCommitContext context) {
        var app = context.App;
        var workspaceId = context.Workspace.WorkspaceId;
        var shown = app.Device.Opened(Origin.WindowId).Tab(Origin.SpaceId);
        var fresh = app.Ids.Next();
        new OpenAddress(workspaceId, Origin.WindowId, Origin.SpaceId, fresh, target.Address, PlacesAsNewTab: true)
            .Commit(app, context.Changes);
        var opened = shown is { } tab && context.Space.Tabs.Any(candidate => candidate.Id == tab && candidate.IsStartPage) ? tab : fresh;
        ArmFallback(target, context, opened);
    }

    /// Opens the address in a new tab of the origin's window and Space, which the window shows when `shows`, for a
    /// pick whose source no longer holds it. A Start Page the window shows stays as it is, since another window may
    /// show it too.
    internal void OpenInNewTab(PaletteAddressTarget target, PaletteCommitContext context, bool shows) {
        if (OpenRouted(target, context, foreground: shows)) return;
        var app = context.App;
        var shown = app.Device.Opened(Origin.WindowId).Tab(Origin.SpaceId) is { } shownId
            && context.Space.Tabs.Any(tab => tab.Id == shownId) ? shownId : (Guid?)null;
        var tab = app.Ids.Next();
        new OpenTab(context.Workspace.WorkspaceId, Origin.WindowId, Origin.SpaceId, tab,
            new TabContent(target.Address, View: null, Title: null), TabPlacement.Current, AfterTabId: shown,
            Shows: shows, TabOpening.NewTab).Commit(app, context.Changes);
        ArmFallback(target, context, tab);
    }

    /// Opens the address behind the currently shown tab.
    internal void OpenBackground(PaletteAddressTarget target, PaletteCommitContext context) {
        if (OpenRouted(target, context, foreground: false)) return;
        var app = context.App;
        var tab = app.Ids.Next();
        new OpenTab(context.Workspace.WorkspaceId, Origin.WindowId, Origin.SpaceId, tab,
            new TabContent(target.Address, View: null, Title: null), TabPlacement.Current, AfterTabId: Origin.TabId,
            Shows: false, TabOpening.NewTab).Commit(app, context.Changes);
        ArmFallback(target, context, tab);
    }

    /// Sends a matching address to another Space while honoring the palette's foreground or background choice.
    private bool OpenRouted(PaletteAddressTarget target, PaletteCommitContext context, bool foreground) {
        var app = context.App;
        if (app.Device.InternalLinkDestination(context.Workspace, context.Space.Id, target.Address) is not { } space) return false;
        var tab = app.Ids.Next();
        Device.OpenRoutedLink(app, context.Changes, context.Workspace.WorkspaceId, Origin.WindowId, space, tab, target.Address, foreground,
            TabOpening.NewTab);
        ArmFallback(target, context, tab, space);
        return true;
    }

    /// Opens the address beside the origin tab.
    internal void OpenSplit(PaletteAddressTarget target, PaletteCommitContext context) {
        if (Origin.TabId is not { } source) throw new Rejected(new PaletteOpeningUnavailable(Opening));
        var app = context.App;
        var tab = app.Ids.Next();
        new OpenLinkInSplit(context.Workspace.WorkspaceId, Origin.WindowId, Origin.SpaceId, tab, source, target.Address)
            .Commit(app, context.Changes);
        ArmFallback(target, context, tab);
    }

    /// Carries a validated fallback to the tab's first matching load.
    private void ArmFallback(PaletteAddressTarget target, PaletteCommitContext context, Guid tabId, Guid? spaceId = null) {
        if (Fallback(target) is { } fallback)
            context.App.Pages.ExpectPaletteLoad(context.Workspace.WorkspaceId, Origin with { SpaceId = spaceId ?? Origin.SpaceId }, tabId,
                fallback);
    }

    /// The fallback applies only to the exact scheme and address produced by the typed text.
    private AddressResolution? Fallback(PaletteAddressTarget target) =>
        target.HttpFallback is { } http && AddressResolution.Schemeless(Text) is { } typed
            && typed.Url == target.Address && typed.HttpFallback == http ? typed : null;

    #endregion
}
