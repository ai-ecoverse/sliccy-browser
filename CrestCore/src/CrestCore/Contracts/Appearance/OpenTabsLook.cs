namespace CrestCore.Contracts;

/// How a Space's open tabs show on a phone or tablet: in rows, as every other
/// list shows its tabs, or as cards that picture each tab's page. The choice
/// holds for every Space and window on this device, and only the interfaces
/// that draw cards offer it. The device store spells a look as its `Name`, so
/// a name never changes, and a look travels as its index in `All`, so `All`
/// is append-only.
public sealed class OpenTabsLook {
    #region Static Variables

    /// Rows one under another, the look a device starts with.
    public static readonly OpenTabsLook Rows = new(name: "rows", title: "Rows", symbol: "list.bullet", showsPictures: false,
        movesSideways: false);

    /// Cards of one size, side by side in lines that wrap down.
    public static readonly OpenTabsLook Grid = new(name: "grid", title: "Grid", symbol: "square.grid.2x2", showsPictures: true,
        movesSideways: false);

    /// Cards laid down the list over one another, a strip of each showing.
    public static readonly OpenTabsLook Stack = new(name: "stack", title: "Stack", symbol: "rectangle.stack", showsPictures: true,
        movesSideways: false);

    /// Large cards in one line, one in the middle at a time.
    public static readonly OpenTabsLook Deck = new(name: "deck", title: "Deck", symbol: "rectangle.split.3x1", showsPictures: true,
        movesSideways: true);

    public static IReadOnlyList<OpenTabsLook> All { get; } = [Rows, Grid, Stack, Deck];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the look is called.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the look.
    public string Symbol { get; }

    /// Whether the look pictures each tab's page, so pictures are worth
    /// keeping.
    public bool ShowsPictures { get; }

    /// Whether a sideways drag over the tabs moves them, rather than the
    /// Space.
    public bool MovesSideways { get; }

    #endregion

    #region Constructors

    private OpenTabsLook(string name, string title, string symbol, bool showsPictures, bool movesSideways) {
        Name = name;
        Title = title;
        Symbol = symbol;
        ShowsPictures = showsPictures;
        MovesSideways = movesSideways;
    }

    #endregion

    #region Actions - Lookup

    public static OpenTabsLook? Named(string? name) => All.FirstOrDefault(look => look.Name == name);

    #endregion
}
