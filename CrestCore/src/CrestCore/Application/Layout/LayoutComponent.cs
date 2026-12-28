using CrestCore.Contracts;

namespace CrestCore.Application;

/// A piece of a window's chrome with its rules: the sizes it may take, how it
/// gives way when its row runs out of room, how tall it stands down a side
/// and how it lands where it is moved. Each kind of piece is one subclass,
/// which the piece's role makes, and its settings are the piece's own
/// fields.
internal abstract class LayoutComponent {
    #region Static Variables

    /// How far apart the held buttons of a field stand.
    public const double HeldButtonReach = 26;

    #endregion

    #region Variables

    public LayoutPiece Piece { get; }

    public LayoutPieceKind Kind => Piece.Kind;

    /// How it gives way where its row runs out of room.
    public virtual LayoutSqueeze Squeeze => OffersMenuRow ? LayoutSqueeze.FoldsIntoMore : LayoutSqueeze.Drops;

    /// The order its row folds it away in: lower first, and zero last of all.
    public virtual int FoldPriority => Kind.FoldPriority;

    /// Whether its row's More menu does what it does once the row folds it
    /// away.
    public virtual bool OffersMenuRow => Kind.Role.OffersMenuRow;

    /// Whether it keeps its place in the window's corner as the sidebar that
    /// leads with it comes and goes.
    public virtual bool KeepsWindowCorner => Kind.KeepsWindowCorner;

    /// Whether it has a form that takes both rows of a two-row bar.
    public virtual bool MaySpanBarRows => Kind.SpansBarRows;

    /// Its share of the room left over among the components that grow
    /// beside it.
    public int Weight => Piece.Weight;

    /// Whether down a wide side it stands under the shown Space's title,
    /// which it may hide.
    public virtual bool HasTitle => false;

    /// Whether it draws Spaces' icons, at a size of the person's choosing.
    public virtual bool DrawsSpaceIcons => false;

    /// The Site Controls it holds while a page's prompts ask from it though
    /// the layout's own can't show them, or nil where it holds no buttons.
    public virtual LayoutHeldButton? AskingSiteControls => null;

    #endregion

    #region Constructors

    protected LayoutComponent(LayoutPiece piece) {
        Piece = piece;
    }

    #endregion

    #region Actions - Making

    /// The component `piece` is, as its role makes it.
    public static LayoutComponent Of(LayoutPiece piece) => piece.Kind.Role.Component(piece);

    #endregion

    #region Actions - Sizing

    /// The narrowest it stands across a row, before it holds anything.
    public virtual double LeastWidth => Kind.MinimumWidth;

    /// How many of its row's columns a control takes, or null for one that
    /// sizes in units of its own.
    public virtual int? ControlColumns => Kind.ControlUnits;

    /// The units it may take across a bar or a row, or null where it has no
    /// form there.
    public virtual LayoutSpan? AcrossSpan => Kind.Bar;

    /// The units its piece keeps where its place gives it none to choose: one
    /// for a control its kind sizes.
    public virtual int FixedUnits => 1;

    /// How many cells it takes down a rail among a row's pieces.
    public virtual int RailCells => 1;

    /// The fewest of `grid`'s columns it takes across a row.
    public int LeastColumns(LayoutColumns grid) {
        if (ControlColumns is { } columns) return columns;
        var least = Kind.MinimumWidth > 0 ? grid.Reaching(LeastWidth) : 0;
        if (Piece.Grows || Kind.Role.IsEmptyRoom) return least;
        return Math.Min(least, Math.Max(1, Piece.Units));
    }

    /// How many of `grid`'s columns it takes across a row when the row has
    /// room: its units, or its least columns where it grows.
    public int FullColumns(LayoutColumns grid) => ControlColumns ?? Math.Max(LeastColumns(grid), Piece.Units);

    /// The piece sized as it starts at `landing`: the size it has kept
    /// where that place allows it, so moving a piece never undoes the size
    /// the person gave it, else the place's standard size. Only down a
    /// side's column does a piece take part of the width, and wherever it
    /// lands it stands where it is dropped, leaving no columns before it.
    public LayoutPiece Landing(LayoutLanding landing, LayoutEditRoom room) =>
        Sized(landing, room) with { Lead = 0, StartsLine = false };

    /// Whether it stands one row tall down a wide side, so a button beside
    /// it makes the two a row.
    public virtual bool StandsOneRow =>
        Kind.SharesRows && !GrowsDown(inRail: false) && (Kind.Role.KeepsHeight || Piece.Units == 1);

    /// The piece across a row in place of the `columns` of a wide side it
    /// stood over: as wide there where it may be, and growing where it took
    /// the width its line left it.
    public LayoutPiece AcrossRow(int columns) {
        if (AcrossSpan is not { } span) return Piece;
        return Piece with {
            Units = Math.Clamp(columns, span.Minimum, span.Maximum),
            Grows = span.Grows && (Piece.Breadth <= 0 || !span.Holds(columns)),
            Breadth = 0,
            Weight = 1,
            Lead = 0,
            StartsLine = false
        };
    }

    private LayoutPiece Sized(LayoutLanding landing, LayoutEditRoom room) {
        var breadth = landing.StoodInColumn && landing.InSideColumn && Kind.SideColumns > 0 && Piece.Breadth >= Kind.SideColumns
            ? Piece.Breadth : 0;
        var along = landing.InRail ? Kind.Rail : Kind.Side;
        if (((landing.InSideColumn ? along : AcrossSpan) ?? AcrossSpan ?? Kind.Side) is not { } span)
            return Piece with { Units = FixedUnits, Grows = false, Breadth = 0 };
        if (Piece.Grows && span.Grows) return Piece with { Breadth = breadth };
        if (landing.Cells is { } cells && !StartsGrowing(span)) {
            var perRow = landing.InSideColumn && !landing.InRail
                ? CellsPerRow(breadth, landing.SideWidth ?? room.Columns.Sizes.StandardSide, room) : 1;
            var units = (cells + perRow - 1) / perRow;
            return Piece with { Units = Math.Clamp(units, span.Minimum, span.Maximum), Grows = false, Breadth = breadth };
        }
        if (!Piece.Grows && span.Holds(Piece.Units)) return Piece with { Breadth = breadth };
        return Piece with { Units = span.Standard, Grows = StartsGrowing(span), Breadth = breadth, IsSized = false };
    }

    /// Whether it starts out growing where `span` lets it grow: wherever it
    /// may.
    public virtual bool StartsGrowing(LayoutSpan span) => span.Grows;

    /// Whether its size counts cells of what a Space holds, so it keeps as
    /// many wherever it goes.
    protected virtual bool CountsCells => false;

    /// How many cells it holds where it stands, down a side `sideWidth` wide
    /// or in `lines` of a bar's rows; null for one sized otherwise.
    public int? CellsHeld(bool inSideColumn, double sideWidth, LayoutEditRoom room) {
        if (!CountsCells) return null;
        if (!inSideColumn) return Piece.Units * (Piece.SpansBarRows ? LayoutEdge.MaximumBarRows : 1);
        return LayoutEdge.IsRailWidth(sideWidth) ? Piece.Units : Piece.Units * CellsPerRow(Piece.Breadth, sideWidth, room);
    }

    /// The piece down a side turned from `oldWidth` wide to `newWidth`,
    /// holding what it held: only one whose size counts cells changes, where
    /// the side turns from a wide side to a rail or back. A rail never
    /// grows, so one that did stops.
    public LayoutPiece Refitted(double oldWidth, double newWidth, LayoutEditRoom room) {
        var isRail = LayoutEdge.IsRailWidth(newWidth);
        if (oldWidth <= 0 || newWidth <= 0 || LayoutEdge.IsRailWidth(oldWidth) == isRail) return Piece;
        if (CellsHeld(inSideColumn: true, oldWidth, room) is not { } cells) return Piece;
        return Sized(new(InSideColumn: true, isRail, cells, newWidth, StoodInColumn: true), room);
    }

    /// How many cells a row holds down a side `sideWidth` wide: one for each
    /// column a piece `breadth` columns wide takes, or each of the side's
    /// when it takes them all.
    protected virtual int CellsPerRow(int breadth, double sideWidth, LayoutEditRoom room) =>
        Math.Max(1, breadth > 0 ? breadth : room.ColumnCount(sideWidth));

    #endregion

    #region Actions - Held Buttons

    /// The piece with today's buttons named, where it holds buttons and
    /// names none of its own, `placed` the parts the layout places itself.
    /// One that holds no buttons stays as it is.
    public virtual LayoutPiece Named(IReadOnlySet<LayoutPart> placed, bool showsCopyLink) => Piece;

    /// Whether it may still take a button that runs `command` in `layout`:
    /// never, for one that holds no buttons.
    public virtual bool Takes(BrowserCommand command, DeviceLayout layout) => false;

    /// The piece holding `held` too, `index` places in from the edge it
    /// stands at among the buttons there, or after them. One that holds no
    /// buttons takes none.
    public virtual LayoutPiece Holding(LayoutHeldButton held, int index) => Piece;

    /// The piece with its button `id` set as `leads` and `showsOnHover` say.
    public virtual LayoutPiece Setting(Guid id, bool leads, bool showsOnHover) => Piece;

    /// The piece with its button `id` leaving it while its command can't run
    /// when `hides`, where that button may.
    public virtual LayoutPiece Hiding(Guid id, bool hides) => Piece;

    /// The piece without its button `id`.
    public virtual LayoutPiece Without(Guid id) => Piece;

    /// Whether a page's prompts have a place to ask from it, standing down a
    /// rail when `inRail`.
    public virtual bool AsksForSite(bool inRail) => Piece.IsSiteControls;

    /// The first rule the buttons it holds break, counting each into
    /// `identities`, and into `parts` where it shows them: one that holds
    /// no buttons holds none.
    internal virtual LayoutProblem? HeldProblem(LayoutPlace place, List<LayoutPart> parts, HashSet<Guid> identities) =>
        Piece.Holds is { Count: > 0 } ? LayoutProblem.NoForm : null;

    #endregion

    #region Actions - Standing Down a Side

    /// How tall it stands down a side, over `columns` of a wide side's
    /// columns or down a rail: as long as an editor stretches it, as many
    /// of its rows as it is given where it may grow down a wide side but
    /// doesn't, or as tall as it stands itself.
    public double ColumnHeight(bool inRail, int columns, LayoutColumnFacts facts) {
        if (facts.StretchId == Piece.Id) return facts.StretchLength;
        if (!inRail && RowsHeight(facts.TabRowPitch) is { } rows) return rows;
        return StandingHeight(inRail, columns, facts);
    }

    /// How tall it stands down a side as it stands itself: a cell for one
    /// that keeps its height, or a field's where it stands as one there; the
    /// widgets' card; or its units' cells.
    protected virtual double StandingHeight(bool inRail, int columns, LayoutColumnFacts facts) {
        if (!inRail && Kind.Role.StandsAsFieldInColumn) return LayoutPieceKind.FieldPoints;
        if (!inRail && Kind.Role.StandsAsCard) return facts.WidgetsHeight;
        return Kind.Role.KeepsHeight ? LayoutPieceKind.UnitPoints : LayoutPieceKind.Span(Math.Max(1, Piece.Units));
    }

    /// How tall its rows stand down a wide side where it may grow there but
    /// doesn't; null where it grows or draws its own height.
    protected virtual double? RowsHeight(double tabRowPitch) {
        if (Kind.IsControl || Piece.Grows || Kind.Side is not { Grows: true }) return null;
        var rows = Math.Max(1, Piece.Units);
        return RowPitch(tabRowPitch) is { } pitch ? rows * pitch : LayoutPieceKind.Span(rows);
    }

    /// How far apart its rows stand down a wide side, where they are what
    /// it lists rather than grid cells, the open tabs' rows standing
    /// `tabRowPitch` apart; null where they are grid cells.
    private double? RowPitch(double tabRowPitch) => Kind.Role.CountsTabRows ? tabRowPitch : null;

    /// The least it shrinks to from `height` where its side runs short: as
    /// few rows as its form down the side allows, or none where it keeps its
    /// height.
    public virtual double LeastColumnHeight(double height, bool inRail, double tabRowPitch) {
        if (Kind.Role.KeepsHeight) return height;
        if ((inRail ? Kind.Rail ?? Kind.Bar : Kind.Side) is not { } span) return height;
        var least = Math.Max(1, span.Minimum);
        var pitch = inRail ? null : RowPitch(tabRowPitch);
        return Math.Min(height, pitch is { } rows ? least * rows : LayoutPieceKind.Span(least));
    }

    /// Whether it grows into what its side leaves: down a wide side as it
    /// is set to where its form there grows, and down a rail as it is set
    /// to.
    public virtual bool GrowsDown(bool inRail) =>
        !Kind.IsControl && Piece.Grows && (inRail || Kind.Side is { Grows: true });

    /// The fewest of a wide side's columns it narrows to: its kind's, and
    /// more where it stands wider, as a field does for the buttons it keeps.
    public int LeastSideColumns {
        get {
            var least = Kind.SideColumns;
            if (least <= 0 || LeastWidth <= Kind.MinimumWidth) return least;
            return Math.Max(least, LayoutColumns.Designed.Reaching(LeastWidth));
        }
    }

    #endregion

    #region Actions - Measuring Across

    /// How wide it stands across a row on `grid` as an editor draws it, its
    /// cells in `lines` of a bar's rows, where a Space has `pinCount` pinned
    /// tabs and `extensionPins` pinned extensions: a control at its columns,
    /// a piece that grows from its least, and anything else at its units or
    /// as many cells as it holds, giving way to its least.
    public LayoutMeasure AcrossMeasure(LayoutGridFacts grid, int lines, int pinCount, int extensionPins) {
        if (GrowsAcrossRow) return new(Piece.Id, LeastWidth, LeastWidth, Grows: true);
        if (ControlColumns is { } columns) return new(Piece.Id, grid.Span(columns), grid.Span(columns), Grows: false);
        var cells = (CellsAcross(pinCount, extensionPins) + Math.Max(1, lines) - 1) / Math.Max(1, lines);
        var full = grid.Span(Math.Max(Math.Max(1, Piece.Units), cells));
        return new(Piece.Id, Math.Min(LeastWidth, full), full, Grows: false);
    }

    /// The cells it takes across a row for what a Space holds, where it
    /// stands a cell for each pin.
    protected virtual int CellsAcross(int pinCount, int extensionPins) => 0;

    #endregion

    #region Actions - Reaching Along Its Line

    /// How far `cells` of what a Space holds reach along its line where it
    /// draws in `form` on `grid`, in `lines` of a bar's rows, where it
    /// measures its own length from them: nowhere for a piece that doesn't.
    public virtual double Reach(LayoutForm form, LayoutGridFacts grid, int lines, int cells) => 0;

    #endregion

    #region Actions - Sizing Where It Draws

    /// How it sizes where `facts` say it draws: the width and height it
    /// stands at, or those its units reach while there is room and the
    /// least it gives way to, and whether it takes what its row or its
    /// column leaves.
    public LayoutPieceSizing Sizing(LayoutSizingFacts facts) {
        var growsAcross = facts.Form.IsAcross && GrowsAcrossRow;
        var fixedWidth = FixedWidth(facts, growsAcross);
        var unitsWidth = UnitsWidth(facts, fixedWidth);
        var fixedHeight = FixedHeight(facts);
        double? unitsHeight =
            fixedHeight is null && !SizesToContent && (facts.Form.IsRail || (facts.InEditor && facts.Form == LayoutForm.Column))
                ? UnitsHeight(facts) : null;
        return new(fixedWidth, unitsWidth, LeastWidthWhere(facts, fixedWidth, unitsWidth, growsAcross), growsAcross,
            !facts.Form.IsAcross && GrowsDown(facts.Form.IsRail), fixedHeight, unitsHeight,
            unitsHeight is { } height ? LeastColumnHeight(height, facts.Form.IsRail, facts.Drawing.TabRowPitch) : null);
    }

    /// Whether it takes the room its row leaves, as it is set to.
    protected virtual bool GrowsAcrossRow => Piece.Grows && !Kind.IsControl;

    /// Whether it measures its own size from what it holds, so nothing sizes
    /// it but what it draws.
    private bool SizesToContent => Kind.Role.SizesToPins;

    /// The width it stands at: a held button's, a rail's cell, a control's
    /// columns, and across a row its units' where it neither grows nor sizes
    /// to what it holds; nothing where its row decides.
    private double? FixedWidth(LayoutSizingFacts facts, bool growsAcross) {
        if (facts.IsHeld) return facts.Drawing.HeldWidth;
        if (facts.Form.IsRail) return LayoutPieceKind.UnitPoints;
        if (ControlColumns is { } columns) return facts.Grid.Span(columns);
        if (!facts.Form.IsAcross || growsAcross || SizesToContent) return null;
        return AcrossWidth(facts);
    }

    /// How wide it stands across a row: as far as its units reach.
    protected virtual double AcrossWidth(LayoutSizingFacts facts) => facts.Grid.Span(Math.Max(1, Piece.Units));

    /// The width its units reach while its row has room, where its least is
    /// narrower, so a narrow row may draw it as narrow as that.
    protected virtual double? UnitsWidth(LayoutSizingFacts facts, double? fixedWidth) =>
        !SizesToContent && !Kind.IsControl && Kind.MinimumWidth > 0 && fixedWidth is { } width && LeastWidth < width
            ? width : null;

    /// The least it narrows to where it takes the room its row leaves or
    /// gives way from its units.
    protected virtual double? LeastWidthWhere(LayoutSizingFacts facts, double? fixedWidth, double? unitsWidth, bool growsAcross) =>
        !SizesToContent && (growsAcross || unitsWidth is not null) ? LeastWidth : null;

    /// The height it stands at: a held button's, across both rows of a bar,
    /// a field's where it stands as one, a cell's for a button and anything
    /// across a row, and down a window's wide side, as many of its rows as
    /// it is given where it may grow there but doesn't; nothing where its
    /// side decides.
    protected virtual double? FixedHeight(LayoutSizingFacts facts) {
        if (facts.IsHeld) return facts.Drawing.HeldHeight;
        if (facts.SpansRows) return facts.Drawing.SpanningHeight;
        if (facts.Form == LayoutForm.Column && !facts.InEditor && RowsHeight(facts.Drawing.TabRowPitch) is { } rows) return rows;
        if (!facts.Form.IsRail && (Kind.Role.StandsAsFieldInColumn || (facts.Form.IsAcross && Kind.Role.StandsAsField)))
            return LayoutPieceKind.FieldPoints;
        return Kind.Role.KeepsHeight || facts.Form.IsAcross ? LayoutPieceKind.UnitPoints : null;
    }

    /// How tall its units reach down a rail, or down a side in the editor:
    /// its rows, as the open tabs count theirs in tab rows, or its cells.
    protected virtual double UnitsHeight(LayoutSizingFacts facts) =>
        facts.Form == LayoutForm.Column && RowsHeight(facts.Drawing.TabRowPitch) is { } rows ? rows : LayoutPieceKind.Span(Math.Max(1, Piece.Units));

    /// Where the buttons it runs stand where `facts` say it draws, without
    /// those `hidden`, their presses reaching over `band` across its run:
    /// none, for one that runs none.
    public virtual LayoutActionPlaces Places(LayoutSizingFacts facts, IReadOnlySet<Guid> hidden, double band) => new([]);

    #endregion

    #region Actions - Settings

    /// What a person sets of it alone in the layout editor, in order, under
    /// what is set of any piece.
    public virtual IEnumerable<LayoutPieceRow> Settings(DescribedPiece piece) => [];

    #endregion

    #region Actions - Resizing

    /// How it sizes where `facts` say it stands: the units its form there
    /// allows, held to the pins it holds and, along a side's row, to the
    /// side's columns; the steps its grabber snaps to; and across a wide
    /// side, the columns it may take, from its fewest to the side's end.
    public LayoutResizing Resizing(LayoutResizeFacts facts) {
        var span = FormSpan(facts) is { } given ? HoldingPins(given, facts) : null;
        if (span is not null && facts.Form.IsAcross && facts.InSide && facts.Line is { } line) {
            var most = Math.Max(1, line.Count);
            var least = Math.Min(span.Minimum, most);
            span = new(least, Math.Min(Math.Max(span.Standard, least), most), Math.Min(span.Maximum, most), span.Grows);
        }
        (int? leastColumns, int? mostColumns, int? earliestColumn, int? latestColumn) = (null, null, null, null);
        if (facts.Across is { } across && Kind.SideColumns > 0) {
            var (least, most) = (LeastSideColumns, across.Count - facts.FirstColumn);
            if (most > least) (leastColumns, mostColumns) = (least, most);
            // Its leading edge reaches back over the columns it leaves
            // empty, and on until it stands at its least.
            var taken = Piece.Breadth > 0 ? Math.Min(Piece.Breadth, most) : most;
            var (earliest, latest) = (Math.Max(0, facts.FirstColumn - Piece.Lead), facts.FirstColumn + taken - least);
            if (latest > earliest) (earliestColumn, latestColumn) = (earliest, latest);
        }
        var steps = facts.Form == LayoutForm.Column && ColumnSteps(facts) is { } column
            ? column
            : facts.Line is { } run
                ? new LayoutSteps(run.Pitch, run.Gap, 0)
                : new LayoutSteps(LayoutPieceKind.UnitPoints + LayoutPieceKind.GapPoints, LayoutPieceKind.GapPoints, 0);
        return new(span, steps.Pitch, steps.Gap, steps.Margin, leastColumns, mostColumns, earliestColumn, latestColumn,
            facts.Form == LayoutForm.Column && FollowsGrabberDown, PinsHeld(facts));
    }

    /// The units its form allows where `facts` say it stands: down a wide
    /// side, its side's where it may grow there or spreads what it holds
    /// over its rows, and none where it stands as tall as it draws; across,
    /// its bar's or else its side's; and down a rail, its rail's or else its
    /// bar's.
    protected virtual LayoutSpan? FormSpan(LayoutResizeFacts facts) =>
        facts.Form == LayoutForm.Column ? Kind.Side is { Grows: true } || Kind.Role.HoldsPins ? Kind.Side : null
        : facts.Form.IsAcross ? AcrossSpan ?? Kind.Side
        : Kind.Rail ?? Kind.Bar;

    /// `span` held to the pins a Space has here, where it holds the pinned
    /// tabs: no size holds fewer than there are.
    protected virtual LayoutSpan HoldingPins(LayoutSpan span, LayoutResizeFacts facts) => span;

    /// The steps its grabber snaps to down a wide side, where they are not
    /// the side's cells; null where they are.
    protected virtual LayoutSteps? ColumnSteps(LayoutResizeFacts facts) => null;

    /// Whether its edge follows its grabber down a wide side, each of its
    /// rows standing far taller than a cell.
    protected virtual bool FollowsGrabberDown => false;

    /// How many pins it holds at its size where `facts` say it stands, or
    /// null where it holds none of the pinned tabs.
    protected virtual int? PinsHeld(LayoutResizeFacts facts) => null;

    #endregion
}
