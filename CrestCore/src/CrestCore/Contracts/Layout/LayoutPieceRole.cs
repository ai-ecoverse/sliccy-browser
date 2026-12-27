using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a kind of piece is to the window: the window's own buttons, a
/// button that runs a command, the address field, the Space's pins, tabs or
/// extensions, a way between Spaces, the widgets' deck, or empty room. Each
/// role says how a piece of it stands among the others, as a field or a cell,
/// how its height counts down a side, whether it holds the Space's pins, and
/// whether a row's More menu does what it does once the row folds it away.
/// Each platform draws every role through its visitor, so a role added here
/// fails to compile until each platform draws it. A role travels as its
/// index in `All`, so `All` is append-only.
[HasVisitor]
public sealed class LayoutPieceRole {
    #region Static Variables

    /// The window's own close, minimize and zoom buttons, which the system
    /// draws where the piece stands.
    public static readonly LayoutPieceRole WindowControls = new(name: "windowControls", component: piece => new LayoutWindowButtons(piece), keepsHeight: true);

    /// A button a cell wide that runs its piece's command, or opens Crest's
    /// menu.
    public static readonly LayoutPieceRole Command = new(name: "command", component: piece => new LayoutCommandButton(piece), keepsHeight: true, offersMenuRow: true);

    /// The field that shows the page's address and opens the command
    /// palette in place: a field tall wherever it stands but a rail.
    public static readonly LayoutPieceRole AddressField = new(name: "addressField", component: piece => new LayoutAddressField(piece), standsAsField: true,
        standsAsFieldInColumn: true, keepsHeight: true, offersMenuRow: true);

    /// The shown Space's pinned tabs as tiles, a cell each across a bar or a
    /// row and down a rail, and down a wide side as rows of tiles.
    public static readonly LayoutPieceRole PinnedTiles = new(name: "pinnedTiles", component: piece => new LayoutPinnedTabs(piece), standsAsPins: true, holdsPins: true,
        offersMenuRow: true);

    /// The shown Space's pinned extensions, a cell each, which take the room
    /// their pins take.
    public static readonly LayoutPieceRole PinnedCells = new(name: "pinnedCells", component: piece => new LayoutPinnedExtensions(piece), holdsPins: true, sizesToPins: true);

    /// The shown Space's open tabs, folders and Split Views: a list of tab
    /// rows down a side, and a strip of chips across a bar.
    public static readonly LayoutPieceRole TabList = new(name: "tabList", component: piece => new LayoutOpenTabs(piece), countsTabRows: true);

    /// Every Space, to switch to in one click.
    public static readonly LayoutPieceRole SpaceSwitcher = new(name: "spaceSwitcher", component: piece => new LayoutSpaceSwitcher(piece), standsAsField: true,
        offersMenuRow: true);

    /// The shown Space as a field that grows into a list of every Space to
    /// pick from.
    public static readonly LayoutPieceRole SpaceSelector = new(name: "spaceSelector", component: piece => new LayoutSpaceSelector(piece), standsAsField: true,
        standsAsFieldInColumn: true, keepsHeight: true, offersMenuRow: true);

    /// The widgets that show while they have something to show, as one deck:
    /// down a side its card, and across a bar its front widget's capsule.
    public static readonly LayoutPieceRole WidgetDeck = new(name: "widgetDeck", component: piece => new LayoutWidgets(piece), standsAsField: true, standsAsCard: true);

    /// Room that holds nothing: it draws only in the editor, and takes what
    /// its run has left whatever its size.
    public static readonly LayoutPieceRole EmptyRoom = new(name: "emptyRoom", component: piece => new LayoutFlexibleSpace(piece), isEmptyRoom: true);

    public static IReadOnlyList<LayoutPieceRole> All { get; } = [
        WindowControls, Command, AddressField, PinnedTiles, PinnedCells, TabList, SpaceSwitcher, SpaceSelector,
        WidgetDeck, EmptyRoom
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether a piece of the role stands a field tall across a bar or a
    /// row, rather than a cell.
    public bool StandsAsField { get; }

    /// Whether it stands a field tall down a wide side's column too.
    public bool StandsAsFieldInColumn { get; }

    /// Whether it keeps its height where its side runs short, rather than
    /// shrinking to its fewest units.
    public bool KeepsHeight { get; }

    /// Whether it stands as far as the shown Space's pins reach: a cell each
    /// across a bar or a row and down a rail, and down a wide side as many
    /// rows of them as it holds, a height it keeps where its side runs
    /// short.
    public bool StandsAsPins { get; }

    /// Whether it holds the Space's pins, so it stands larger than its size
    /// where they outrun it.
    public bool HoldsPins { get; }

    /// Whether it takes the room its pins take, a cell each, which it
    /// measures itself, and none while it has none.
    public bool SizesToPins { get; }

    /// Whether its rows down a wide side are tab rows, at the person's tab
    /// size and spacing, rather than grid cells.
    public bool CountsTabRows { get; }

    /// Whether down a wide side it stands as tall as its card.
    public bool StandsAsCard { get; }

    /// Whether it is room that holds nothing: it draws only in the editor,
    /// and takes what its run has left whatever its size.
    public bool IsEmptyRoom { get; }

    /// Whether a row's More menu does what the piece does once the row
    /// folds it away, where its command works from a menu.
    internal bool OffersMenuRow { get; }

    /// Makes the component a piece of the role is to the layout pass.
    internal Func<LayoutPiece, LayoutComponent> Component { get; }

    #endregion

    #region Constructors

    private LayoutPieceRole(string name, Func<LayoutPiece, LayoutComponent> component, bool standsAsField = false, bool standsAsFieldInColumn = false,
        bool keepsHeight = false, bool standsAsPins = false, bool holdsPins = false, bool sizesToPins = false,
        bool countsTabRows = false, bool standsAsCard = false, bool isEmptyRoom = false, bool offersMenuRow = false) {
        Name = name;
        Component = component;
        StandsAsField = standsAsField;
        StandsAsFieldInColumn = standsAsFieldInColumn;
        KeepsHeight = keepsHeight;
        StandsAsPins = standsAsPins;
        HoldsPins = holdsPins;
        SizesToPins = sizesToPins;
        CountsTabRows = countsTabRows;
        StandsAsCard = standsAsCard;
        IsEmptyRoom = isEmptyRoom;
        OffersMenuRow = offersMenuRow;
    }

    #endregion
}
