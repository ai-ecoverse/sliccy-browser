namespace CrestCore.Contracts;

/// How a button of the window's chrome draws what it runs. Most commands are
/// `Plain`, a glyph that runs its command, and need no drawing of their own;
/// the others stand for the page's history, its load, its site, the files it
/// brings or the Space's extensions. Each platform draws every view through
/// its visitor, so a view added here fails to compile until each platform
/// draws it.
[HasVisitor]
public sealed class CommandButtonView {
    #region Static Variables

    /// The command's symbol, which runs it.
    public static readonly CommandButtonView Plain = new(name: "plain");

    /// A step through the page's history, which lists the pages that way.
    public static readonly CommandButtonView HistoryStep = new(name: "historyStep");

    /// Loads the page again, and stops it while it loads.
    public static readonly CommandButtonView Reload = new(name: "reload");

    /// The site's permissions, identity and passwords, which open beside the
    /// button. A page's prompts ask from it, so it always shows; in a layout
    /// with neither it nor an address field, each page asks for itself.
    public static readonly CommandButtonView SiteControls = new(name: "siteControls", worksFromMenu: false, asksForSite: true);

    /// The Library, on whose button new files pile.
    public static readonly CommandButtonView Library = new(name: "library", carriesNewFiles: true);

    /// The downloads, whose button takes new files from the Library's.
    public static readonly CommandButtonView Downloads = new(name: "downloads", carriesNewFiles: true);

    /// The Space's extensions, which list beside the button.
    public static readonly CommandButtonView Extensions = new(name: "extensions", worksFromMenu: false);

    public static IReadOnlyList<CommandButtonView> All { get; } = [
        Plain, HistoryStep, Reload, SiteControls, Library, Downloads, Extensions
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether a row's More menu runs the command once the row folds its
    /// button away. One that shows what it opens beside its button doesn't.
    public bool WorksFromMenu { get; }

    /// Whether new files can pile on the button, their count drawn over its
    /// corner.
    public bool CarriesNewFiles { get; }

    /// Whether a page's prompts ask from the button wherever it stands, so a
    /// row never folds it away, and an address field that shows it on hover
    /// brings it out while a site asks.
    public bool AsksForSite { get; }

    /// Whether the button may leave its row while its command can't run: any
    /// but the one a page's prompts ask from.
    public bool MayHide => !AsksForSite;

    #endregion

    #region Constructors

    private CommandButtonView(string name, bool worksFromMenu = true, bool carriesNewFiles = false, bool asksForSite = false) {
        Name = name;
        WorksFromMenu = worksFromMenu;
        CarriesNewFiles = carriesNewFiles;
        AsksForSite = asksForSite;
    }

    #endregion
}
