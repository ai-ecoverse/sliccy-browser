namespace CrestCore.Contracts;

/// What one open window shows: the Space on screen, the tab it shows in each
/// Space it has shown, and the column shares of the split groups it has
/// resized. A Space without an entry has not been shown in this window yet; an
/// entry without a tab shows nothing. `Cards` are the tabs its content shows
/// side by side in each Space where it shows a tab.
/// `UnavailableCommands` are the commands the window cannot run now, and
/// `ShowsSpaceManager` whether it lays every Space out over its pages.
/// `CameForTab` says the window went to the Space it shows for the tab it
/// shows there, such as a link sent to that Space or a tab it followed, so the
/// tab opens. A window that went to the Space itself shows a Start Page in
/// place of a tab whose page is not loaded.
/// `PinnedRoom` is how many more tabs may be pinned in the Space it shows, as
/// many as its layout has room for beside those there: nothing or less where
/// its pinned tabs are full.
///
/// The Apple read model keeps it in a hand-written `WindowStateModel`, which
/// also observes each shown tab on its own; a test there fails when this
/// record gains a field the model misses.
public sealed record WindowState(Guid Id, Guid WorkspaceId, Guid ShownSpaceId, IReadOnlyList<ShownTab> ShownTabs,
    IReadOnlyList<SplitColumnShares> SplitColumnShares, IReadOnlyList<ShownCards> Cards,
    IReadOnlyList<BrowserCommand> UnavailableCommands, bool ShowsSpaceManager, bool CameForTab, int PinnedRoom) {
    #region Actions - Equality

    public bool Equals(WindowState? other) => other is not null
        && Id == other.Id
        && WorkspaceId == other.WorkspaceId
        && ShownSpaceId == other.ShownSpaceId
        && ShownTabs.SequenceEqual(other.ShownTabs)
        && SplitColumnShares.SequenceEqual(other.SplitColumnShares)
        && Cards.SequenceEqual(other.Cards)
        && UnavailableCommands.SequenceEqual(other.UnavailableCommands)
        && ShowsSpaceManager == other.ShowsSpaceManager
        && CameForTab == other.CameForTab
        && PinnedRoom == other.PinnedRoom;

    public override int GetHashCode() => HashCode.Combine(Id, WorkspaceId, ShownSpaceId, ShownTabs.Count);

    #endregion
}
