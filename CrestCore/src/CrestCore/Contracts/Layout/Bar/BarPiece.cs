namespace CrestCore.Contracts;

/// One thing a person may stand in the bar, or in the column beside it on a
/// folding phone: the site's address, which is always in the bar, or a
/// button. A piece says how soon it leaves a bar that has no room for all of
/// them. The device store spells a piece as its `Name`, so a name never
/// changes, and a piece travels as its index in `All`, so `All` is
/// append-only. Its order is the order the editor lists what the bar doesn't
/// hold.
public sealed class BarPiece {
    #region Static Variables

    public static readonly BarPiece Address = new(name: "address", title: "Address", symbol: "magnifyingglass", BarPieceView.Address,
        leaves: 0, staysInRow: true);
    public static readonly BarPiece Back = new(name: "back", title: "Back", symbol: "chevron.backward", BarPieceView.HistoryStep,
        leaves: 4, BrowserCommand.Back);
    public static readonly BarPiece Forward = new(name: "forward", title: "Forward", symbol: "chevron.forward",
        BarPieceView.HistoryStep, leaves: 3, BrowserCommand.Forward);
    public static readonly BarPiece Tabs = new(name: "tabs", title: "Tabs", symbol: "square.on.square", BarPieceView.Tabs, leaves: 0);
    public static readonly BarPiece Spaces = new(name: "spaces", title: "Spaces", symbol: "square.stack", BarPieceView.Spaces, leaves: 1);
    public static readonly BarPiece Site = new(name: "site", title: "Site", symbol: "ellipsis.circle", BarPieceView.Site,
        leaves: 0, BrowserCommand.ShowSiteControls);
    public static readonly BarPiece Reload = new(name: "reload", title: "Reload", symbol: "arrow.clockwise", BarPieceView.Reload,
        leaves: 2, BrowserCommand.ReloadOrStop);
    public static readonly BarPiece NewTab = new(name: "newTab", title: "New Tab", symbol: "plus", BarPieceView.NewTab,
        leaves: 1, BrowserCommand.NewTab);
    public static readonly BarPiece Share = new(name: "share", title: "Share", symbol: "square.and.arrow.up", BarPieceView.Share,
        leaves: 1, BrowserCommand.SharePage);
    public static readonly BarPiece Save = new(name: "save", title: "Save", symbol: "bookmark", BarPieceView.Command,
        leaves: 1, BrowserCommand.ToggleSelectedTabSaved);
    public static readonly BarPiece Find = new(name: "find", title: "Find", symbol: "text.magnifyingglass", BarPieceView.Command,
        leaves: 1, BrowserCommand.FindInPage);
    public static readonly BarPiece Reader = new(name: "reader", title: "Reader", symbol: "doc.plaintext", BarPieceView.Command,
        leaves: 1, BrowserCommand.ToggleReaderMode);
    public static readonly BarPiece Downloads = new(name: "downloads", title: "Downloads", symbol: "arrow.down.circle",
        BarPieceView.Command, leaves: 1, BrowserCommand.ShowDownloads);
    public static readonly BarPiece Library = new(name: "library", title: "Library", symbol: "books.vertical", BarPieceView.Library,
        leaves: 1, BrowserCommand.ToggleLibrary);
    public static readonly BarPiece Private = new(name: "private", title: "Private", symbol: "eyeglasses", BarPieceView.Private, leaves: 1);

    public static IReadOnlyList<BarPiece> All { get; } = [
        Address, Back, Forward, Tabs, Spaces, Site, Reload, NewTab, Share, Save, Find, Reader, Downloads, Library, Private
    ];

    #endregion

    #region Variables

    /// What the piece draws.
    public BarPieceView View { get; }

    /// The command behind the piece, or null for one that runs none: the
    /// address, the tabs, the Spaces and private browsing.
    public BrowserCommand? Command { get; }

    public string Name { get; }

    /// What the editor calls the piece, in a word that fits under it.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the piece.
    public string Symbol { get; }

    /// How soon the piece leaves a bar without room for every piece: those
    /// with the lowest number first, and at 0 never.
    internal int Leaves { get; }

    /// Whether the piece always stands in the bar's row, as the address does.
    internal bool StaysInRow { get; }

    #endregion

    #region Constructors

    private BarPiece(string name, string title, string symbol, BarPieceView view, int leaves, BrowserCommand? command = null,
        bool staysInRow = false) {
        View = view;
        Command = command;
        Name = name;
        Title = title;
        Symbol = symbol;
        Leaves = leaves;
        StaysInRow = staysInRow;
    }

    #endregion

    #region Actions - Lookup

    internal static BarPiece? Named(string? name) => All.FirstOrDefault(piece => piece.Name == name);

    #endregion
}
