namespace CrestCore.Contracts;

/// How a piece of the bar is drawn. Most are a plain button that runs a
/// command; the others show more than that, such as the site's address, how
/// many tabs there are or the menu of a page's history. Only the iPhone and
/// iPad app draws them, through the generated visitor. A view travels as its
/// index in `All`, so `All` is append-only.
[HasVisitor]
public sealed class BarPieceView {
    #region Static Variables

    /// The site's name, which opens the palette.
    public static readonly BarPieceView Address = new(name: "address");

    /// A step back or forward, whose menu lists the pages that way.
    public static readonly BarPieceView HistoryStep = new(name: "historyStep");

    /// The way to the open tabs.
    public static readonly BarPieceView Tabs = new(name: "tabs");

    /// The shown Space's crest, which lists the Spaces.
    public static readonly BarPieceView Spaces = new(name: "spaces");

    /// Site Controls, with a mark while the site asks for something.
    public static readonly BarPieceView Site = new(name: "site");

    /// Reload, or Stop while the page loads.
    public static readonly BarPieceView Reload = new(name: "reload");

    /// A new tab, whose menu lists the tabs closed last.
    public static readonly BarPieceView NewTab = new(name: "newTab");

    /// The system's share sheet, which opens from the button.
    public static readonly BarPieceView Share = new(name: "share");
    public static readonly BarPieceView Library = new(name: "library");

    /// Private browsing, turned on and off.
    public static readonly BarPieceView Private = new(name: "private");

    /// A plain button that runs the piece's command.
    public static readonly BarPieceView Command = new(name: "command");

    public static IReadOnlyList<BarPieceView> All { get; } = [
        Address, HistoryStep, Tabs, Spaces, Site, Reload, NewTab, Share, Library, Private, Command
    ];

    #endregion

    #region Variables

    public string Name { get; }

    #endregion

    #region Constructors

    private BarPieceView(string name) => Name = name;

    #endregion
}
