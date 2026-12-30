using CrestCore.Application;

namespace CrestCore.Contracts;

/// The rows that copy the picked pages' addresses and file the picks among
/// the pinned, open and saved tabs or into a new folder or group. Pinned tabs alone are unpinned, and
/// saved tabs alone unsaved; any other selection may hold tabs to pin or save.
public sealed partial class SelectionMenuAction {
    #region Static Variables

    /// Copies each picked page's address, as Super Copy leaves it, when every
    /// picked tab is a page the core would keep loaded; otherwise it says why
    /// not.
    public static readonly SelectionMenuAction CopyLinks = new(name: "copyLinks", MenuLabel.CopyLinkUrls, symbol: "link",
        offers: HoldsTabs, allows: _ => true,
        perform: (subject, turn) => {
            if (subject.Scope.Refusal(Releasing(subject)) is { } refusal) {
                turn.Announce(refusal);
                return;
            }
            var links = new List<CopiedLink>();
            foreach (var member in subject.Selected.Members) {
                if (subject.Scope.Space.Tabs.FirstOrDefault(tab => tab.Id == member.Id) is not { } tab
                    || !tab.Surface.ShowsPage || subject.Scope.Address(tab) is not { } url) {
                    turn.Announce(new WebPagesOnly(member.Id));
                    return;
                }
                links.Add(CopiedLink.FromUrl(turn.App, url, tab.DisplayTitle));
            }
            turn.Request(new CopyLinkUrls(links));
        }, hasShortcut: true);

    public static readonly SelectionMenuAction Unpin = Filing(name: "unpin", MenuLabel.UnpinTabs, symbol: "pin.slash",
        TabPlacement.Current, offers: subject => HoldsTabsAlone(subject) && subject.AllIn(TabPlacement.Pinned));

    /// Pins every tab the picks hold, taking those in a picked folder out of
    /// it, since a folder is never pinned.
    public static readonly SelectionMenuAction Pin = Filing(name: "pin", MenuLabel.PinTabs, symbol: "pin", TabPlacement.Pinned,
        offers: subject => HoldsTabs(subject) && !subject.AllIn(TabPlacement.Pinned), filed: subject => subject.Tabs);

    public static readonly SelectionMenuAction Unsave = Filing(name: "unsave", MenuLabel.UnsaveTabs, symbol: "bookmark.slash",
        TabPlacement.Current,
        offers: subject => HoldsTabsAlone(subject) && !subject.AllIn(TabPlacement.Pinned) && subject.AllIn(TabPlacement.Saved));

    public static readonly SelectionMenuAction Save = Filing(name: "save", MenuLabel.SaveTabs, symbol: "bookmark",
        TabPlacement.Saved, offers: MixesSections);

    public static readonly SelectionMenuAction MoveToCurrentTabs = Filing(name: "moveToCurrentTabs", MenuLabel.MoveToCurrentTabs,
        symbol: "rectangle.stack", TabPlacement.Current, offers: subject => subject.HoldsFolders || MixesSections(subject));

    /// Moves picks that hold folders to the saved tabs, whole.
    public static readonly SelectionMenuAction MoveToSavedTabs = Filing(name: "moveToSavedTabs", MenuLabel.MoveToSavedTabs,
        symbol: "bookmark", TabPlacement.Saved, offers: subject => subject.HoldsFolders);

    /// Files the picked tabs into a new group, whose name then starts editing.
    /// A group holds only tabs, so it takes those in a picked folder of the
    /// open tabs, which goes once it is empty. A saved folder would stay
    /// behind empty, so picks with one have no group to offer.
    public static readonly SelectionMenuAction NewGroup = MakingFolder(name: "newGroup", MenuLabel.NewGroup,
        symbol: "rectangle.stack.badge.plus", TabPlacement.Current, FolderKind.Group, opensSavedTabs: false,
        offers: subject => HoldsTabs(subject) && subject.Outside(TabPlacement.Current) is not { HoldsFolders: true });

    public static readonly SelectionMenuAction NewCurrentTabsFolder = MakingFolder(name: "newCurrentTabsFolder",
        MenuLabel.NewCurrentTabsFolder, symbol: "folder.badge.plus", TabPlacement.Current, FolderKind.Folder,
        opensSavedTabs: false, offers: _ => true);

    public static readonly SelectionMenuAction NewSavedFolder = MakingFolder(name: "newSavedFolder", MenuLabel.NewSavedFolder,
        symbol: "folder.badge.plus", TabPlacement.Saved, FolderKind.Folder, opensSavedTabs: true, offers: _ => true);

    /// Saves the picked tabs at the top level of the saved tabs, from Move to
    /// Folder.
    public static readonly SelectionMenuAction SaveToSavedTabs = Filing(name: "saveToSavedTabs", MenuLabel.SavedTabs,
        symbol: "bookmark", TabPlacement.Saved, offers: HoldsTabsAlone);

    #endregion

    #region Actions - Filing

    /// Whether the picked tabs are neither all pinned nor all saved, so any
    /// of them may be pinned, saved or moved among the open tabs.
    private static bool MixesSections(SelectionMenuSubject subject) => HoldsTabsAlone(subject)
        && !subject.AllIn(TabPlacement.Pinned) && !subject.AllIn(TabPlacement.Saved);

    /// Lets the picked tabs' pages unload, whose refusal says which picked tab
    /// is no page the core keeps.
    private static KeepTabsLoaded Releasing(SelectionMenuSubject subject) =>
        new(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Selection, Keeps: false);

    #endregion
}
