using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Gives a tab that shows a native view or the Start Page the web address
/// `Input` names, resolved by its Space's address rules as `Navigate` resolves
/// one and titled by its host, so a page can open for it and load there. A
/// Start Page among the open tabs goes where the app's preferences put a new
/// tab at an end of them. A
/// saved tab that belonged nowhere, as a Start Page opened in a saved folder
/// does, comes to belong to that address. A
/// tab that already shows a web page keeps its address until its engine
/// reports where the navigation landed, so the intent changes nothing for it.
/// Refused when the workspace, Space or tab is not there, the Space is locked
/// or being deleted, or `Input` names nothing a page can load, as blank input
/// does.
public sealed record NavigateTab(Guid WorkspaceId, Guid SpaceId, Guid TabId, string Input) : SessionIntent(WorkspaceId) {
    #region Variables

    /// A palette can replace an unhosted tab's address before its page opens.
    internal bool ReplacesUnhostedPage { get; init; }

    /// A palette names the concrete address its pick chose, which the tab takes as it is, as a page loads a held
    /// address, rather than by the rules for typed text, which refuse an address longer than typing allows.
    internal bool HoldsAddress { get; init; }

    #endregion

    #region Actions - Session

    /// Gives a tab that shows no web page the address the intent's input
    /// resolves to by its Space's rules, on an engine that shows internal
    /// pages when `allowsInternalPages`, titled by its host, so a page can open
    /// for it; see `NavigateTab`. A tab that already shows a web page is left
    /// as it is.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        var stored = space.Tabs.FirstOrDefault(tab => tab.Id == TabId) ?? throw new Rejected(new UnknownTab(TabId));
        bool allowsInternalPages = turn.Pages?.OpensInternalPages ?? false;
        var url = (HoldsAddress ? AddressResolution.Held(Input, allowsInternalPages) : null)
            ?? AddressResolution.Loading(Input, workspace.SearchCatalog.For(space.Settings.BrowsingPreferences, workspace.Kind.IsPrivate),
                allowsInternalPages);
        var tab = BrowserTab.Restore(stored);
        if (tab.Content.IsWebPage && !ReplacesUnhostedPage) return new(turn.Basis, SyncStaging.PageReport);
        tab.ObserveAppearance(url, new WebAddress(url).HostTitle);
        tab.BelongToShownAddressIfNone();
        var tabs = space.Tabs.Select(candidate => candidate.Id == TabId ? tab.State : candidate);
        return new(turn.Basis.Replacing(workspace.PlacingFilledStartPages(turn.Basis, space, space with { Tabs = [.. tabs] }, turn.Now)),
            SyncStaging.PageReport);
    }

    #endregion
}
