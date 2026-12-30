using CrestCore.Contracts;

namespace CrestCore.Domain;

/// Where a saved or pinned tab belongs in its Space while a move keeps it in
/// another workspace: `Tab` as it left, and `Following`, the tabs and folders
/// listed after it in its folder or section, nearest first.
internal sealed record TabHome(TabState Tab, IReadOnlyList<Guid> Following) {
    #region Actions - Leaving

    /// The home the tab leaves in `space`, or null for an open tab, which
    /// belongs nowhere.
    public static TabHome? Of(SpaceState space, Guid tabId) {
        var tab = space.Tabs.Single(held => held.Id == tabId);
        if (!tab.Placement.IsDurable) return null;
        var rows = SidebarOutline.Of(space.Tabs, space.Folders).Lists
            .First(list => list.Section == tab.Placement && list.FolderId == tab.FolderId).Rows;
        var listed = rows.SelectMany(row => row.Listed).ToArray();
        var showsSavedPage = tab.SavedUrl is not null && tab.Url is not null && !tab.IsAwayFromSavedAddress;
        return new(showsSavedPage ? tab.KeepingSavedAppearance() : tab, [.. listed.SkipWhile(id => id != tabId).Skip(1)]);
    }

    #endregion

    #region Actions - Returning

    /// `tab`, this tab as another workspace holds it, belonging again to the
    /// address it was saved at. One left without a page comes back as it was.
    public TabState Belonging(TabState tab) => tab.IsStartPage ? Tab with { FolderId = null, SplitGroupId = null, Placement = tab.Placement }
        : tab with {
            SavedUrl = Tab.SavedUrl,
            SavedTitle = Tab.SavedTitle,
            SavedFaviconUrl = Tab.SavedFaviconUrl,
            SavedIconAccent = Tab.SavedIconAccent
        };

    /// `tab` once closing it returned it to its saved address.
    public TabState PutAway(TabState tab) =>
        Tab.SavedAddress is { } saved ? (Belonging(tab) with { Placement = Tab.Placement }).ReturnedTo(saved) : tab;

    #endregion
}
