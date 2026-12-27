namespace CrestCore.Contracts;

/// Why a layout cannot be kept, as the editor tells the person when a drop or
/// a size would break it. Each problem is one rule the whole layout is held
/// to after every change. A problem travels as its index in `All`, so `All`
/// is append-only.
public sealed class LayoutProblem {
    #region Static Variables

    public static readonly LayoutProblem MissingEdge = new(name: "missingEdge", message: "The layout is missing one of its edges.");

    public static readonly LayoutProblem RepeatedPiece = new(name: "repeatedPiece",
        message: "That piece is already in the layout. Each piece fits once.");

    public static readonly LayoutProblem RepeatedIdentity = new(name: "repeatedIdentity",
        message: "Two pieces in the layout are the same piece.");

    public static readonly LayoutProblem MissingOpenTabs = new(name: "missingOpenTabs", message: "Every layout keeps the open tabs.");

    public static readonly LayoutProblem MissingWindowButtons = new(name: "missingWindowButtons",
        message: "Every layout keeps the window buttons.");

    public static readonly LayoutProblem MissingSiteRoute = new(name: "missingSiteRoute",
        message: "The address field keeps Site Controls unless they stand somewhere else.");

    public static readonly LayoutProblem WindowButtonsPlace = new(name: "windowButtonsPlace",
        message: "The window buttons go first on the window’s top edge: in a wide sidebar’s first row, the top bar’s first row, or a top corner of its own.");

    public static readonly LayoutProblem ControlOutsideRow = new(name: "controlOutsideRow",
        message: "Buttons go in a bar or in a button row.");

    public static readonly LayoutProblem BarHoldsRows = new(name: "barHoldsRows", message: "A bar holds rows of pieces.");

    public static readonly LayoutProblem NestedRow = new(name: "nestedRow", message: "A button row holds pieces, not other rows.");

    public static readonly LayoutProblem ClosedEdgeHoldsPieces = new(name: "closedEdgeHoldsPieces",
        message: "Open the edge before putting pieces in it.");

    public static readonly LayoutProblem SizeOutOfRange = new(name: "sizeOutOfRange", message: "That piece doesn’t come in that size.");

    public static readonly LayoutProblem SideWidth = new(name: "sideWidth",
        message: "A sidebar can’t be that wide or that narrow.");

    public static readonly LayoutProblem TooManyRows = new(name: "tooManyRows", message: "A bar holds up to two rows.");

    public static readonly LayoutProblem NoForm = new(name: "noForm", message: "That piece doesn’t fit there.");

    public static readonly LayoutProblem TooManyPieces = new(name: "tooManyPieces",
        message: "That’s as many pieces as fit there.");

    public static readonly LayoutProblem UnknownKeptItem = new(name: "unknownKeptItem",
        message: "That piece came from a newer version of Crest, and this version no longer has it.");

    public static readonly LayoutProblem CornerPlace = new(name: "cornerPlace",
        message: "Only a corner of its own holds pieces, between an open bar and a sidebar wider than a rail.");

    public static readonly LayoutProblem MissingWidgets = new(name: "missingWidgets",
        message: "Every layout keeps Widgets, so a waiting update always has somewhere to show.");

    public static readonly LayoutProblem MissingAppMenu = new(name: "missingAppMenu", message: "Every layout keeps Crest’s menu.");

    /// A side arranged by touch widens for its rows, but only so far.
    public static readonly LayoutProblem SideRowFull = new(name: "sideRowFull",
        message: "That’s as many buttons as fit in a sidebar’s row.");

    public static IReadOnlyList<LayoutProblem> All { get; } = [
        MissingEdge, RepeatedPiece, RepeatedIdentity, MissingOpenTabs, MissingWindowButtons, MissingSiteRoute, WindowButtonsPlace,
        ControlOutsideRow, BarHoldsRows, NestedRow, ClosedEdgeHoldsPieces, SizeOutOfRange, SideWidth, TooManyRows, NoForm,
        TooManyPieces, UnknownKeptItem, CornerPlace, MissingWidgets, MissingAppMenu, SideRowFull
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the person is told.
    [Localized]
    public string Message { get; }

    #endregion

    #region Constructors

    private LayoutProblem(string name, string message) {
        Name = name;
        Message = message;
    }

    #endregion
}
