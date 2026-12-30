using CrestCore.Application;

namespace CrestCore.Contracts;

/// A piece the touch editor offers for the wide window: a button that runs a
/// command, or a kind of piece with a form for touch. It says what the piece is
/// in words for a finger, where the Mac's kinds speak of a pointer, and how
/// wide it stands. A piece travels as its index in `All`, so `All` is
/// append-only, and its order is the tray's.
public sealed class TouchLayoutPiece {
    #region Static Variables

    public static readonly TouchLayoutPiece Back = new(name: "back", BrowserCommand.Back);
    public static readonly TouchLayoutPiece Forward = new(name: "forward", BrowserCommand.Forward);
    public static readonly TouchLayoutPiece Reload = new(name: "reload", BrowserCommand.ReloadOrStop);
    public static readonly TouchLayoutPiece SiteControls = new(name: "siteControls", BrowserCommand.ShowSiteControls,
        symbol: "ellipsis.circle");
    public static readonly TouchLayoutPiece Sidebar = new(name: "sidebar", BrowserCommand.ToggleSidebar, title: "Sidebar");
    public static readonly TouchLayoutPiece NewTab = new(name: "newTab", BrowserCommand.NewTab);
    public static readonly TouchLayoutPiece Share = new(name: "share", BrowserCommand.SharePage);
    public static readonly TouchLayoutPiece Library = new(name: "library", BrowserCommand.ToggleLibrary);
    public static readonly TouchLayoutPiece PrivateBrowsing = new(name: "privateBrowsing", BrowserCommand.NewPrivateWindow,
        title: "Private Browsing", about: "Goes to private browsing, and back.");
    public static readonly TouchLayoutPiece Settings = new(name: "settings", BrowserCommand.OpenSettings, about: "Opens Settings.");

    /// Room that pushes what stands on either side of it apart.
    public static readonly TouchLayoutPiece SpaceBetween = new(name: "spaceBetween", LayoutPieceKind.FlexibleSpace, title: "Space Between",
        symbol: "arrow.left.and.right", about: "Pushes the pieces on either side apart.", TouchPieceWidths.Room);

    public static readonly TouchLayoutPiece Address = new(name: "address", LayoutPieceKind.AddressField, title: "Address",
        symbol: "magnifyingglass", about: "Fills its bar or its row. In a narrow side it is a search button.", TouchPieceWidths.Field);

    public static readonly TouchLayoutPiece PinnedTabs = new(name: "pinnedTabs", LayoutPieceKind.PinnedTabs, title: "Pinned Tabs",
        symbol: "pin", about: "The Space’s pinned tabs. Tiles in a side, a run of icons in a bar.", TouchPieceWidths.Pins);

    public static readonly TouchLayoutPiece OpenTabs = new(name: "openTabs", LayoutPieceKind.OpenTabs, title: "Open Tabs",
        symbol: "list.bullet.rectangle",
        about: "Takes the room the other pieces leave. In a bar it is a strip of tabs, in a narrow side it is icons. Always in the layout.",
        TouchPieceWidths.Field);

    /// The way between Spaces: every Space side by side, or one button.
    public static readonly TouchLayoutPiece Spaces = new(name: "spaces", LayoutPieceKind.SpaceSwitcher, title: "Spaces",
        symbol: "square.stack", about: "Tap to change Space. Swiping anywhere on the tabs does the same.", TouchPieceWidths.Spaces,
        otherKind: LayoutPieceKind.SpaceSelector);

    public static readonly TouchLayoutPiece NowPlaying = new(name: "nowPlaying", LayoutPieceKind.Widgets, title: "Now Playing",
        symbol: "music.note", about: "Shows while something plays, and leaves its room to Open Tabs when nothing does.",
        TouchPieceWidths.Media);

    public static IReadOnlyList<TouchLayoutPiece> All { get; } = [
        Back, Forward, Reload, SiteControls, Sidebar, NewTab, Share, Library, PrivateBrowsing, Settings, SpaceBetween, Address,
        PinnedTabs, OpenTabs, Spaces, NowPlaying
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// The kind of piece it is in a layout.
    public LayoutPieceKind Kind { get; }

    /// The command its button runs, or null for one that is no button.
    public BrowserCommand? Command { get; }

    /// What the editor calls the piece.
    [Localized]
    public string Title { get; }

    /// What the piece is and does, which the editor says while it is picked.
    [Localized]
    public string About { get; }

    /// The SF Symbol that stands for the piece.
    public string Symbol { get; }

    /// How wide the piece stands.
    private readonly TouchPieceWidths widths;

    /// What the piece may be in a layout, which places it in any of them.
    private readonly IReadOnlyList<LayoutPart> parts;

    #endregion

    #region Constructors

    private TouchLayoutPiece(string name, BrowserCommand command, string? title = null, string? symbol = null, string? about = null) {
        Name = name;
        Kind = LayoutPieceKind.Actions;
        Command = command;
        Title = title ?? command.ShortTitle ?? command.Title;
        About = about ?? command.Summary ?? Title;
        Symbol = symbol ?? command.Symbol;
        widths = TouchPieceWidths.Button;
        parts = [LayoutPart.Of(command)];
    }

    private TouchLayoutPiece(string name, LayoutPieceKind kind, string title, string symbol, string about, TouchPieceWidths widths,
        LayoutPieceKind? otherKind = null) {
        Name = name;
        Kind = kind;
        Title = title;
        About = about;
        Symbol = symbol;
        this.widths = widths;
        parts = otherKind is null ? [new(kind)] : [new(kind), new(otherKind)];
    }

    #endregion

    #region Actions - Offering

    /// Whether a person may still add the piece to `layout`: one that stands
    /// nowhere in it, or that a layout may hold many of. A button the address
    /// field holds is placed.
    internal bool IsOffered(DeviceLayout layout) => Kind.AllowsMany || (Command is { } command
        ? layout.Button(command) is null
        : !layout.Pieces().SelectMany(piece => piece.Parts).Any(parts.Contains));

    #endregion

    #region Actions - Sizing

    /// How wide `piece` of a layout stands: as this set says, or a button wide
    /// for one it has no width for, such as one button for the Spaces.
    internal static TouchPieceWidths Widths(LayoutPiece piece) =>
        All.FirstOrDefault(each => piece.Parts.Contains(each.parts[0]))?.widths ?? TouchPieceWidths.Button;

    #endregion
}
