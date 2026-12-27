using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// How many grid units a piece may take in one form, the size it takes when
/// placed, and whether it may grow into the room its region has left, which
/// it starts doing unless its component says otherwise. A side
/// counts units down its column and a bar or row counts them across; one unit
/// is a button's cell, `LayoutPieceKind.UnitPoints`, and pinned tabs count
/// rows of tiles down a wide side and tiles down a rail.
public sealed record LayoutSpan(int Minimum, int Standard, int Maximum, bool Grows) {
    #region Actions - Bounds

    /// Whether a piece may take `units` in this form.
    public bool Holds(int units) => units >= Minimum && units <= Maximum;

    #endregion
}

#endregion

/// A kind of piece the window's chrome is built from. Each kind says what it
/// is called and what it does, what it is to the window, how it sizes in a
/// side and in a bar, whether every layout must keep it, what the editor says
/// is true of it, and in which order a row that runs out of room folds it
/// into its overflow menu. Every button that runs a command is one kind, and
/// the command says the rest; the button that opens Crest's menu runs none. A control is a fixed-size button that sits in a
/// bar or in a button row of a side. The device store spells a kind as its
/// `Name`, so a name never changes, and a kind travels as its index in `All`,
/// which means something only within one build.
public sealed class LayoutPieceKind {
    #region Static Variables

    /// The window's close, minimize and zoom buttons. Every layout keeps them
    /// once, at the start of the window's top edge.
    public static readonly LayoutPieceKind WindowButtons = new(name: "windowButtons", title: "Window Buttons",
        symbol: "circle.grid.3x1",
        summary: "Close, minimize and zoom the window.",
        role: LayoutPieceRole.WindowControls,
        missing: LayoutProblem.MissingWindowButtons, controlUnits: 2, foldPriority: 0, hasRailForm: false, keepsWindowCorner: true);

    /// The address field, which opens the command palette in place.
    public static readonly LayoutPieceKind AddressField = new(name: "addressField", title: "Address Field",
        symbol: "magnifyingglass",
        summary: "Where the page’s address shows. Click it to search or go somewhere new.",
        role: LayoutPieceRole.AddressField,
        side: new(1, 1, 1, false), bar: new(5, 8, 16, true), sideColumns: 3, minimumWidth: 130, foldPriority: 0,
        holdsButtons: true);

    /// The Space's pinned tabs, which slide with their Space.
    public static readonly LayoutPieceKind PinnedTabs = new(name: "pinnedTabs", title: "Pinned Tabs", symbol: "pin",
        summary: "The tabs you pin in this Space, as tiles.",
        role: LayoutPieceRole.PinnedTiles,
        side: new(1, 2, 4, true), rail: new(1, 4, 12, false), bar: new(3, 5, 11, false), sideColumns: 2, minimumWidth: 80,
        foldPriority: 6, isPerSpace: true, spansBarRows: true, hidesWhenEmpty: true);

    /// The Space's open tabs, folders and Split Views: in a side, the Space's
    /// title and menu over its saved and open tabs, which the title folds
    /// away; in a bar, a strip of chips. Every layout keeps it once.
    public static readonly LayoutPieceKind OpenTabs = new(name: "openTabs", title: "Open Tabs", symbol: "list.bullet.rectangle",
        summary: "The Space’s open tabs, folders and Split Views.",
        role: LayoutPieceRole.TabList,
        missing: LayoutProblem.MissingOpenTabs, side: new(2, 4, 14, true), bar: new(5, 11, 40, true), sideColumns: 4, minimumWidth: 160,
        foldPriority: 0, isPerSpace: true);

    public static readonly LayoutPieceKind SpaceSwitcher = new(name: "spaceSwitcher", title: "Space Switcher",
        symbol: "square.stack",
        summary: "Every Space, to switch to in one click.",
        role: LayoutPieceRole.SpaceSwitcher,
        side: new(1, 1, 4, false), bar: new(3, 5, 16, true), sideColumns: 2, minimumWidth: 80, foldPriority: 5);

    /// The extensions the Space pinned, where the engine runs extensions,
    /// which slide with their Space: a cell each, as a button stands. Its
    /// size is how many it holds: rows of its columns down a wide side,
    /// cells down a rail, columns across a bar or a row.
    public static readonly LayoutPieceKind PinnedExtensions = new(name: "pinnedExtensions", title: "Pinned Extensions",
        symbol: "puzzlepiece.extension",
        summary: "The extensions you pin in this Space, a cell each.",
        role: LayoutPieceRole.PinnedCells,
        side: new(1, 1, 4, false), rail: new(1, 4, 12, false), bar: new(1, 4, 11, false), sideColumns: 1, minimumWidth: Span(1),
        foldPriority: 7, isPerSpace: true, spansBarRows: true, hidesWhenEmpty: true);

    /// The widgets that show while they have something to show, such as a
    /// waiting update and what's playing in a tab, as one deck: newest in
    /// front, its dots stepping between them. Down a side it is the deck's
    /// card; across a bar, the front widget's field-tall capsule, which may
    /// be made wider; in a rail, a cell that opens its card. Every layout
    /// keeps it, as no one can turn the update's card off, so a waiting
    /// update always has somewhere to show.
    public static readonly LayoutPieceKind Widgets = new(name: "widgets", title: "Widgets", symbol: "rectangle.stack",
        summary: "What’s playing, a waiting update and other widgets, as one deck.",
        role: LayoutPieceRole.WidgetDeck,
        missing: LayoutProblem.MissingWidgets, side: new(1, 1, 1, false), bar: new(4, 5, 8, false), sideColumns: 4, minimumWidth: 120,
        foldPriority: 8, isConditional: true, spansBarRows: true, hidesWhenEmpty: true);

    /// Empty room that pushes pieces apart, drawn only while editing. It is
    /// also somewhere to drag the window by.
    public static readonly LayoutPieceKind FlexibleSpace = new(name: "flexibleSpace", title: "Flexible Space",
        symbol: "arrow.left.and.right",
        summary: "Empty room that pushes pieces apart, seen only while editing. You can drag the window by it.",
        role: LayoutPieceRole.EmptyRoom,
        allowsMany: true, side: new(1, 1, 6, true), bar: new(1, 1, 8, true), sideColumns: 1, minimumWidth: 0, foldPriority: 0);

    /// The shown Space as a field, the address field's shape, that grows
    /// into a list of every Space under its profile to pick from: one row
    /// across a side's row, a bar or a side's column, and a crest in a cell
    /// down a rail or under three columns. A layout may keep it beside the
    /// Space Switcher or instead of it.
    public static readonly LayoutPieceKind SpaceSelector = new(name: "spaceSelector", title: "Space Selector",
        symbol: "chevron.up.chevron.down",
        summary: "The shown Space. Click it for a list of every Space to pick from.",
        role: LayoutPieceRole.SpaceSelector,
        side: new(1, 1, 1, false), rail: new(1, 1, 1, false), bar: new(1, 5, 8, true), sideColumns: 1, minimumWidth: Span(1),
        foldPriority: 5);

    /// Up to four buttons that each run a command, which the piece names. A
    /// command says what its button is called and draws, and how it stands;
    /// the kind says what a group of them is, as the tray offers one to put
    /// buttons in.
    public static readonly LayoutPieceKind Actions = new(name: "actions", title: "Button Group", symbol: "square.grid.2x2",
        summary: "Up to four buttons that stand together and move as one. Drag buttons in and out of it.",
        role: LayoutPieceRole.Command,
        controlUnits: 1, foldPriority: CommandButton.Plain.FoldPriority);

    /// The button that opens Crest's menu where the platform has no menu bar
    /// to hold it, as on Windows, where every layout keeps it once. The
    /// platform's rule for its window buttons says whether a layout may hold
    /// it (`WindowButtonsRule.Offers`).
    public static readonly LayoutPieceKind AppMenu = new(name: "appMenu", title: "Crest Menu",
        symbol: "line.3.horizontal",
        summary: "Everything Crest can do, in one menu.",
        role: LayoutPieceRole.Command,
        missing: LayoutProblem.MissingAppMenu, controlUnits: 1, foldPriority: 0, keepsWindowCorner: true);

    public static IReadOnlyList<LayoutPieceKind> All { get; } = [
        WindowButtons, AddressField, PinnedTabs, OpenTabs, SpaceSwitcher, PinnedExtensions, Widgets, FlexibleSpace, SpaceSelector,
        Actions, AppMenu
    ];

    /// One grid unit, in points: a button's cell, as today's sidebar draws
    /// its buttons.
    public const double UnitPoints = 30;

    /// The room between two grid units side by side, in points, as today's
    /// sidebar sets its buttons apart.
    public const double GapPoints = 1;

    /// A row of chrome, in points: as tall as the window's title bar, its
    /// cells on the window buttons' line.
    public const double RowPoints = 48;

    /// How tall a field stands in its row, in points: the address field and
    /// the Space switcher's capsule.
    public const double FieldPoints = 36;

    /// The room from a wide side's full-width pieces to its edges, in
    /// points. The room between them down the side follows the person's
    /// sidebar spacing, as today's sidebar does.
    public const double SideInsetPoints = 8;

    #endregion

    #region Variables

    public string Name { get; }

    /// What the piece is called in the editor's gallery and its menus.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the piece, and the icon a rail draws.
    public string Symbol { get; }

    /// What the piece is and does, which the editor shows under its name.
    [Localized]
    public string Summary { get; }

    /// Whether every layout keeps exactly one, where the platform offers it.
    public bool IsRequired => Missing is not null;

    /// Whether every layout a person arranges by touch keeps one.
    public bool IsRequiredByTouch => WindowButtonsRule.System.Keeps(this);

    /// The rule a layout without the piece breaks, or null for a piece a
    /// layout may leave out.
    internal LayoutProblem? Missing { get; }

    /// Whether a layout may hold more than one.
    public bool AllowsMany { get; }

    /// How many grid units a control takes across its row, or null for a
    /// piece that sizes in units of its own: one square cell for a button,
    /// which a group of them widens, and two for the window's buttons. A control sits in a bar or a button row
    /// only.
    public int? ControlUnits { get; }

    /// How the piece sizes on its own in a wide side's column, or null when it
    /// goes in a row there.
    public LayoutSpan? Side { get; }

    /// How the piece sizes on its own down a rail: as down a wide side, but
    /// for the pinned tabs, which count rows of tiles across a wide side and
    /// tiles down a rail.
    public LayoutSpan? Rail { get; }

    /// How the piece sizes in a bar or a row, or null for a control.
    public LayoutSpan? Bar { get; }

    /// The fewest of a wide side's columns the piece narrows to, so that
    /// another stands beside it, or zero for a piece that always takes the
    /// side's whole width.
    public int SideColumns { get; }

    /// The narrowest the piece draws in a bar or row, in points, before its
    /// row folds it away.
    public double MinimumWidth { get; }

    /// The order a full row folds pieces into its overflow menu: lower folds
    /// first, and zero last of all.
    public int FoldPriority { get; }

    /// Whether the piece has a form for a rail, which draws it as an icon.
    public bool HasRailForm { get; }

    /// Whether the piece shows the shown Space's own content, which slides
    /// with the Space when it changes.
    public bool IsPerSpace { get; }

    /// Whether the piece shows only while it has something to show, such as
    /// media playing.
    public bool IsConditional { get; }

    /// Whether the piece holds buttons at its ends, as the address field does.
    public bool HoldsButtons { get; }

    /// Whether the piece takes no room while it has nothing to show, as the
    /// Space's pins while it has none and the widgets while none has
    /// anything to show. The editor draws where it goes all the same.
    public bool HidesWhenEmpty { get; }

    /// Whether the piece has a form that takes both rows of a two-row bar:
    /// the widgets' card, and the pins' cells in two rows, as they may stand
    /// in more than one row down a side. A group of actions has one too, and
    /// a plain button none, so a piece of actions answers for itself.
    public bool SpansBarRows { get; }

    /// Whether the piece keeps its place in the window's corner as the
    /// sidebar that leads with it comes and goes, as the window's buttons and
    /// Crest's menu do: a top bar holds it there while the sidebar hides.
    internal bool KeepsWindowCorner { get; }

    /// What the piece is to the window, which says how it stands among the
    /// others and how each platform draws it.
    public LayoutPieceRole Role { get; }

    /// Whether a row of buttons down a side takes the piece: a button, or
    /// one that stands a row tall there.
    public bool SharesRows => IsControl || (Side is { Minimum: 1 } && !Role.StandsAsCard && !Role.StandsAsPins);

    /// Whether the piece is a fixed-size control.
    internal bool IsControl => ControlUnits is not null;

    /// What is true of the piece wherever it stands, which the editor lists
    /// under its settings.
    public IReadOnlyList<LayoutPieceTrait> Traits => [.. LayoutPieceTrait.All.Where(trait => trait.Describes(this))];

    #endregion

    #region Constructors

    private LayoutPieceKind(string name, string title, string summary, LayoutPieceRole role, string symbol,
        LayoutProblem? missing = null, bool allowsMany = false, int? controlUnits = null, LayoutSpan? side = null, LayoutSpan? rail = null, LayoutSpan? bar = null, int sideColumns = 0,
        double? minimumWidth = null, int foldPriority = 0, bool hasRailForm = true, bool isPerSpace = false,
        bool isConditional = false, bool holdsButtons = false, bool spansBarRows = false, bool hidesWhenEmpty = false,
        bool keepsWindowCorner = false) {
        Name = name;
        Title = title;
        Symbol = symbol;
        Summary = summary;
        Role = role;
        Missing = missing;
        AllowsMany = allowsMany;
        ControlUnits = controlUnits;
        Side = side;
        Rail = rail ?? side;
        Bar = bar;
        SideColumns = sideColumns;
        MinimumWidth = minimumWidth ?? (controlUnits is { } units ? Span(units) : 0);
        FoldPriority = foldPriority;
        HasRailForm = hasRailForm;
        IsPerSpace = isPerSpace;
        SpansBarRows = spansBarRows;
        IsConditional = isConditional;
        HoldsButtons = holdsButtons;
        HidesWhenEmpty = hidesWhenEmpty;
        KeepsWindowCorner = keepsWindowCorner;
    }

    #endregion

    #region Actions - Lookup

    /// How far `units` grid units reach, with the gaps between them.
    public static double Span(int units) => units * UnitPoints + Math.Max(0, units - 1) * GapPoints;

    public static LayoutPieceKind? Named(string? name) => All.FirstOrDefault(kind => kind.Name == name);

    #endregion

    #region Actions - Placing

    /// A new piece of this kind, sized as it starts in a side's column when
    /// `inSideColumn`, or in a bar or row otherwise.
    public LayoutPiece Placed(Guid id, bool inSideColumn) {
        var span = (inSideColumn ? Side : Bar) ?? Bar ?? Side;
        var piece = new LayoutPiece(id, this, span?.Standard ?? 1, Grows: false);
        return span is null ? piece : piece with { Grows = piece.Component.StartsGrowing(span) };
    }

    #endregion
}
