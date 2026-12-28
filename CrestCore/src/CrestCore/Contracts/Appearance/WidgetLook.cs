namespace CrestCore.Contracts;

/// How the widget deck shows its widgets, one choice for the whole deck so
/// stepping between widgets never changes its size: Compact, a field-tall
/// capsule of the front widget's artwork and title, or Full, each widget's
/// card. A device starts in its platform's `StandardWidgetLook`. The device
/// store spells a look as its `Name`, so a name never changes, and a look
/// travels as its index in `All`, so `All` is append-only.
public sealed class WidgetLook {
    #region Static Variables

    public static readonly WidgetLook Compact = new(name: "compact", title: "Compact", symbol: "rectangle.compress.vertical",
        chevronSymbol: "chevron.down", points: LayoutPieceKind.FieldPoints, showsCards: false);

    /// Each widget's card.
    public static readonly WidgetLook Full = new(name: "full", title: "Full", symbol: "rectangle.expand.vertical",
        chevronSymbol: "chevron.up", points: 138, showsCards: true);

    public static IReadOnlyList<WidgetLook> All { get; } = [Compact, Full];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the look is called, in the deck's menu and the layout editor.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the look in a menu.
    public string Symbol { get; }

    /// The chevron a widget in the other look shows to switch to this one:
    /// down to collapse, up to expand, as the deck grows up from the
    /// sidebar's foot.
    public string ChevronSymbol { get; }

    /// How tall the deck's front widget stands down a wide side, in points.
    public double Points { get; }

    /// Whether the deck shows each widget's card, rather than its compact
    /// face.
    public bool ShowsCards { get; }

    #endregion

    #region Constructors

    private WidgetLook(string name, string title, string symbol, string chevronSymbol, double points, bool showsCards) {
        Name = name;
        Title = title;
        Symbol = symbol;
        ChevronSymbol = chevronSymbol;
        Points = points;
        ShowsCards = showsCards;
    }

    #endregion

    #region Actions - Lookup

    public static WidgetLook? Named(string? name) => All.FirstOrDefault(look => look.Name == name);

    #endregion
}
