namespace CrestCore.Contracts;

/// What a folder of the sidebar is, a folder or a group, and what its menus
/// offer and do differently for each, as the Mac's `BrowserFolderKind` says
/// it: a folder wears artwork, holds folders and asks before it goes with
/// what it holds; a group holds only open tabs at the top level and ungroups
/// at once, since its tabs stay where they are.
internal sealed class FolderKind {
    #region Static Variables

    public static readonly FolderKind Folder = new(isGroup: false, holdsFolders: true, showsArtwork: true,
        menuSymbol: "folder.fill", newTitle: "New Folder", titled: titles => titles.Folder, archivedLabel: MenuLabel.FolderArchived);

    public static readonly FolderKind Group = new(isGroup: true, holdsFolders: false, showsArtwork: false,
        menuSymbol: "rectangle.stack.fill", newTitle: "New Group", titled: titles => titles.Group,
        archivedLabel: MenuLabel.GroupArchived);

    public static IReadOnlyList<FolderKind> All { get; } = [Folder, Group];

    #endregion

    #region Variables

    /// Whether folders of this kind are groups.
    public bool IsGroup { get; }

    /// Whether folders go inside it, and it inside other folders.
    public bool HoldsFolders { get; }

    /// Whether it wears artwork a person chooses beside its title.
    public bool ShowsArtwork { get; }

    /// The symbol a menu that lists folders of this kind by name shows
    /// beside each, in the folder's color.
    public string MenuSymbol { get; }

    /// The English name the core gives a folder of this kind it makes for a
    /// menu row when the platform sends no name in the person's language.
    public string NewTitle { get; }

    /// What the window says once the open tabs a folder of this kind holds
    /// are archived together.
    public MenuLabel ArchivedLabel { get; }

    /// This kind's name among those a platform sends in the person's language.
    private readonly Func<NewFolderTitles, string> titled;

    #endregion

    #region Constructors

    private FolderKind(bool isGroup, bool holdsFolders, bool showsArtwork, string menuSymbol, string newTitle,
        Func<NewFolderTitles, string> titled, MenuLabel archivedLabel) {
        IsGroup = isGroup;
        HoldsFolders = holdsFolders;
        ShowsArtwork = showsArtwork;
        MenuSymbol = menuSymbol;
        NewTitle = newTitle;
        ArchivedLabel = archivedLabel;
        this.titled = titled;
    }

    #endregion

    #region Actions - Lookup

    /// The kind `folder` is.
    public static FolderKind Of(FolderState folder) => All.First(kind => kind.IsGroup == folder.IsGroup);

    /// The name a new folder of this kind takes: the platform's from `titles`,
    /// or English without them. The person renames it at once.
    public string NewTitleIn(NewFolderTitles? titles) => titles is null ? NewTitle : titled(titles);

    /// How a menu row draws `folder` among folders of its kind listed by
    /// name: this kind's symbol in the folder's color.
    public MenuIcon Icon(FolderState folder) => new TintedSymbolMenuIcon(MenuSymbol, folder.DisplayColor);

    #endregion
}
