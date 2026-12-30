namespace CrestCore.Contracts;

/// The words a sidebar widget's card puts around what it shows.
public sealed class SidebarWidgetLabel {
    #region Static Variables

    /// The tab that plays, while it has no title.
    public static readonly SidebarWidgetLabel MediaTab = new(name: "mediaTab", text: "Media tab");

    /// What plays, while the page gives it no title.
    public static readonly SidebarWidgetLabel MediaFromTab = new(name: "mediaFromTab", text: "Media from this tab");

    /// What plays, while neither the page nor its tab has a title.
    public static readonly SidebarWidgetLabel UntitledMedia = new(name: "untitledMedia", text: "Untitled media");

    public static readonly SidebarWidgetLabel ShowTab = new(name: "showTab", text: "Show tab %@");
    public static readonly SidebarWidgetLabel ShowTabPlaying = new(name: "showTabPlaying", text: "Show tab playing %@");

    /// The card in the deck's page indicator.
    public static readonly SidebarWidgetLabel NowPlayingTab = new(name: "nowPlayingTab", text: "Now Playing, %@");
    public static readonly SidebarWidgetLabel UpdateAvailable = new(name: "updateAvailable", text: "Update Available");

    /// The offered update, while the feed gives it no title.
    public static readonly SidebarWidgetLabel CrestUpdate = new(name: "crestUpdate", text: "Crest Update");
    public static readonly SidebarWidgetLabel Version = new(name: "version", text: "Version %@");
    public static readonly SidebarWidgetLabel Build = new(name: "build", text: "Build %@");
    public static readonly SidebarWidgetLabel VersionAndBuild = new(name: "versionAndBuild", text: "Version %@ · Build %@");

    /// The status of a release offered only on the website.
    public static readonly SidebarWidgetLabel WebsiteRelease = new(name: "websiteRelease", text: "Website release");

    public static IReadOnlyList<SidebarWidgetLabel> All { get; } = [
        MediaTab, MediaFromTab, UntitledMedia, ShowTab, ShowTabPlaying, NowPlayingTab, UpdateAvailable, CrestUpdate, Version,
        Build, VersionAndBuild, WebsiteRelease
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// The English words, which are also their catalog key.
    [Localized(AllowsFormat = true)]
    public string Text { get; }

    #endregion

    #region Constructors

    private SidebarWidgetLabel(string name, string text) {
        Name = name;
        Text = text;
    }

    #endregion

    #region Actions - Lookup

    public static SidebarWidgetLabel? Named(string? name) => All.FirstOrDefault(label => label.Name == name);

    #endregion
}
