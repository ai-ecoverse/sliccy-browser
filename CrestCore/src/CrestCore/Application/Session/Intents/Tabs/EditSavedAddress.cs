using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Makes the address a person typed as `Address` the one a saved or pinned
/// tab belongs to, read by its Space's rules for typed text. A page the tab
/// has loaded in any window stays, so the tab is away from its saved address
/// until it returns; a tab at its saved address with no loaded page goes
/// with it. Refused with `UnsupportedAddress` for text that names no address
/// a Space holds, as a search or an address with a user name does, and with
/// `NoSavedAddress` for a tab that belongs nowhere.
public sealed record EditSavedAddress(Guid WorkspaceId, Guid SpaceId, Guid TabId, string Address) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var url = AddressResolution.Saved(Address, workspace.Searches(SpaceId));
        // Without the device's pages nothing says the tab has none, so its address stays.
        var isLoaded = turn.Pages?.LoadedTabs(WorkspaceId).Contains(TabId) ?? true;
        SessionSavedImage? saved = null;
        var edit = workspace.Organizing(turn.Basis, SpaceId, SyncStaging.Edit, edited => {
            var tab = edited.Tab(TabId);
            var before = tab.State;
            tab.EditSavedAddress(url, isLoaded);
            if (tab.State.SavedAddress == before.SavedAddress) return;
            // A tab that went with it wears no image of the page it left.
            var change = tab.State.FaviconUrl != before.FaviconUrl ? TabSavedImageChange.Restore : TabSavedImageChange.Keep;
            saved = new(TabId, change, tab.State.SavedFaviconUrl);
        });
        return saved is null ? edit : edit with { Events = SessionTabEvents.None with { SavedImages = [saved] } };
    }

    #endregion
}
