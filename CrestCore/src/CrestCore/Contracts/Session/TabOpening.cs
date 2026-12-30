namespace CrestCore.Contracts;

/// Why a tab opens, which says where among the open tabs it goes and whether
/// it joins the folder of the tab it opened from: a tab that goes beside
/// another, as one an extension or an agent opens does, a link, or a new tab
/// the person asked for. An opening travels as its index in `All`, so `All` is
/// append-only.
public sealed class TabOpening {
    #region Static Variables

    /// A tab that goes beside another, as one an extension opens by itself or
    /// one an agent opens: directly after the tab it names, or where its
    /// section puts a new tab, and in no folder.
    public static readonly TabOpening Beside = new(name: "beside", position: _ => null, isPersons: false, followsShownTab: false);

    /// Every link that opens in a tab, whether the person followed it or
    /// picked it from a menu, its page opened a tab for it, or another app
    /// sent it, and what opens as one: a visit from History, a page Crest
    /// points to, and a search for selected text. It goes where links open.
    public static readonly TabOpening Link = new(name: "link", position: preferences => preferences.PositionForLinks);

    /// A tab the person asked for, as New Tab or an address they typed for
    /// one: where new tabs open, saved with a saved folder it joins.
    public static readonly TabOpening NewTab = new(name: "newTab", position: preferences => preferences.NewTabPosition,
        savesInSavedFolder: true);

    public static IReadOnlyList<TabOpening> All { get; } = [Beside, Link, NewTab];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether the tab joins a saved folder too, saved there, rather than only
    /// a folder of the open tabs or a group.
    internal bool SavesInSavedFolder { get; }

    /// Whether the tab, when it names no tab it opened from, goes by the one
    /// the window shows in its Space.
    internal bool FollowsShownTab { get; }

    /// Whether the person asked for the tab themselves, so one that opens
    /// behind counts among the window's recent tabs.
    internal bool IsPersons { get; }

    /// The place the person's preferences give the tab, or null for beside the
    /// tab it opened from and outside its folder.
    private readonly Func<AppPreferences, NewTabPosition?> position;

    #endregion

    #region Constructors

    private TabOpening(string name, Func<AppPreferences, NewTabPosition?> position, bool savesInSavedFolder = false,
        bool isPersons = true, bool followsShownTab = true) {
        Name = name;
        this.position = position;
        SavesInSavedFolder = savesInSavedFolder;
        IsPersons = isPersons;
        FollowsShownTab = followsShownTab;
    }

    #endregion

    #region Actions - Placing

    /// Where `preferences` put the tab among the open tabs, or null when they
    /// leave it beside the tab it opened from and outside its folder.
    internal NewTabPosition? Position(AppPreferences preferences) => position(preferences);

    #endregion
}
