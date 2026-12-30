using CrestCore.Contracts;

namespace CrestCore.Application;

/// Stands the pieces of a layout where its editor draws them, once the
/// window's edges and corners stand: down each side as its column shares it,
/// and along each row as it fits, every piece kept in reach, at `sizes`. `drawing`,
/// `column` and `editor` say what the platform knows of how it draws them.
internal sealed class EditedPieces(LayoutSizes sizes, LayoutDrawingFacts drawing, LayoutColumnFacts column, LayoutEditorFacts editor) {
    #region Types

    /// How a piece stands where an edge or a corner puts it: its form,
    /// whether in a side, the columns there, the room its row or its column
    /// spans, how many of a bar's rows it takes, whether it shares the bar
    /// with another row, and the first of a wide side's columns it stands
    /// over and how many.
    private sealed record Place(LayoutForm Form, bool InSide, LayoutGrid Grid, LayoutFrame Reach, int Lines = 1, bool SharesBar = false,
        int FirstColumn = 0, int Columns = 0);

    #endregion

    #region Variables

    private readonly List<StandingPiece> standing = [];
    private readonly List<StandingRow> rows = [];
    private readonly List<StandingPiece> groups = [];

    /// Every piece stood so far, in order.
    public IReadOnlyList<StandingPiece> Standing => standing;

    /// The groups among the pieces in sight, in order.
    public IReadOnlyList<StandingPiece> Groups => groups;

    /// Every row stood so far, in order.
    public IReadOnlyList<StandingRow> Rows => rows;

    #endregion

    #region Actions - Standing Down a Side

    /// Stands `parts`, what a side holds, down `frame` in `form`, on the
    /// columns of `grid`, its first row on the line of the window's own
    /// buttons where the side `reachesTop`, and `headEnd` short of its end, or
    /// where it `leavesTitleBand`, its pieces below that.
    public void StandSide(LayoutEdgeParts parts, LayoutForm form, LayoutFrame frame, LayoutGrid grid, bool reachesTop, bool leavesTitleBand,
        double headEnd) {
        if (frame.IsEmpty) return;
        var inRail = form.IsRail;
        IReadOnlyList<LayoutColumnBlock> Blocks(IReadOnlyList<LayoutItem> part) => new LayoutSideColumn(part, grid.Count, inRail).Blocks(column).Blocks;
        var foot = Blocks(parts.Foot);
        IReadOnlyList<LayoutColumnBlock> blocks = [.. Blocks(parts.Head), .. Blocks(parts.Body), .. foot];
        var items = parts.Head.Concat(parts.Body).Concat(parts.Foot).ToList();
        var room = LayoutSideColumn.Room([.. blocks.Select(block => block.IsBand)], inRail, leavesTitleBand, items.FirstOrDefault() is LayoutRow,
            editor.BlockGap);
        var share = new LayoutColumnShare([.. blocks.Select(block => new LayoutBlockMeasure(block.Height, block.Least, block.Grows, block.Weight))])
            .Share(frame.Height - room.Top - room.Bottom - room.Gaps.Sum());
        var inset = inRail ? 0 : sizes.Inset;
        var side = new Place(form, InSide: true, grid, Reach: frame.Inset(room.Top, inset, room.Bottom, inset));
        var y = frame.Y + room.Top;
        for (var index = 0; index < blocks.Count; index++) {
            if (index > 0) y += room.Gaps[index - 1];
            // With nothing growing, what is left stands before the foot.
            if (index == blocks.Count - foot.Count) y += share.Leftover;
            var band = new LayoutFrame(frame.X, y, frame.Width, share.Heights[index]);
            var startsWindow = index == 0 && reachesTop && !room.ClearsTitle;
            StandBlock(blocks[index], items, band, side, startsWindow ? TitleShift(band.Height) : 0, index == 0 ? headEnd : 0);
            y += band.Height;
        }
    }

    /// Stands `block`, some of `items`, in `band`, the room its side gives it
    /// from edge to edge, as what `side` holds stands: a row across it,
    /// `shift` below its middle and `endInset` short of its end, a rail's
    /// cells in the middle of it, and a line's pieces each over its columns,
    /// as tall as the line where it grows there and as tall as itself
    /// otherwise.
    private void StandBlock(LayoutColumnBlock block, IReadOnlyList<LayoutItem> items, LayoutFrame band, Place side, double shift,
        double endInset) {
        var held = block.Places.Select(place => (Place: place, Item: items.First(item => item.Id == place.ItemId))).ToList();
        var row = held[0].Item as LayoutRow;
        if (row is not null) rows.Add(new(row.Id, band));
        if (side.Form.IsRail) {
            StandCells(held[0].Item, band, side);
        } else if (row is not null) {
            var cells = band.Inset(leading: sizes.Inset, trailing: sizes.Inset + endInset) with {
                Y = band.Y + (LayoutPieceKind.RowPoints - LayoutPieceKind.FieldPoints) / 2 + shift,
                Height = LayoutPieceKind.FieldPoints
            };
            StandRow(row, side with { Form = LayoutForm.Row, Reach = cells });
        } else {
            foreach (var (place, item) in held)
                if (item is LayoutPiece piece)
                    Stand(piece, side with { FirstColumn = place.First, Columns = place.Columns }, new(
                        band.X + sizes.Inset + place.First * side.Grid.Pitch, band.Y, side.Grid.Span(place.Columns),
                        place.Grows ? band.Height : Math.Min(band.Height, place.Height)));
        }
    }

    /// Stands `item` down a rail, in the middle of `band`: a piece as tall as
    /// the band, and a row's pieces each its cells, one above another.
    private void StandCells(LayoutItem item, LayoutFrame band, Place place) {
        var cell = band with { X = band.MidX - LayoutPieceKind.UnitPoints / 2, Width = LayoutPieceKind.UnitPoints };
        if (item is LayoutPiece alone) {
            Stand(alone, place, cell);
            return;
        }
        foreach (var piece in item.Pieces()) {
            cell = cell with { Height = Sizing(piece, place).FixedHeight ?? LayoutPieceKind.UnitPoints };
            Stand(piece, place, cell);
            cell = cell with { Y = cell.MaxY + LayoutPieceKind.GapPoints };
        }
    }

    #endregion

    #region Actions - Standing Across a Bar

    /// Stands what `bar` holds on the columns of `grid`: its rows one above
    /// another, between the pieces that take both of them at its start and its
    /// end.
    public void StandBar(LayoutEdgePlacement bar, LayoutGrid grid) {
        var inner = bar.Frame.Inset(leading: sizes.Inset, trailing: sizes.Inset) with {
            Y = bar.Frame.Y + BarRowInset + (bar.Edge == LayoutEdge.Top ? TitleShift(LayoutEdge.UnitDepth) : 0),
            Height = drawing.SpanningHeight
        };
        var both = new Place(LayoutForm.Row, InSide: false, grid, inner, LayoutEdge.MaximumBarRows);
        double Width(LayoutPiece piece) => piece.Component.AcrossMeasure(grid.Facts, both.Lines, column.PinCount, column.ExtensionPins).Full;
        var (start, end) = (inner.X, inner.MaxX);
        foreach (var piece in bar.Parts.Leading.OfType<LayoutPiece>()) {
            Stand(piece, both, inner with { X = start, Width = Width(piece) });
            start += Width(piece) + grid.Gap;
        }
        foreach (var piece in bar.Parts.Trailing.OfType<LayoutPiece>().Reverse()) {
            Stand(piece, both, inner with { X = end - Width(piece), Width = Width(piece) });
            end -= Width(piece) + grid.Gap;
        }
        var lines = bar.Parts.Body.OfType<LayoutRow>().ToList();
        for (var index = 0; index < lines.Count; index++) {
            var cells = new LayoutFrame(start, inner.Y + index * LayoutEdge.BarRowPitch, Math.Max(0, end - start), LayoutPieceKind.FieldPoints);
            rows.Add(new(lines[index].Id, cells));
            StandRow(lines[index], new(LayoutForm.Row, InSide: false, grid, cells, SharesBar: lines.Count > 1));
        }
    }

    /// Stands what `corner` holds, where it is a corner of its own, on the
    /// bars' columns, `grid`: a row level with its bar's row nearest the
    /// window's edge.
    public void StandCorner(LayoutCornerPlacement corner, LayoutGrid grid) {
        if (corner.Row is not { } row) return;
        var y = corner.Corner.Bar == LayoutEdge.Top
            ? corner.Frame.Y + BarRowInset + TitleShift(LayoutEdge.UnitDepth)
            : corner.Frame.MaxY - BarRowInset - LayoutPieceKind.FieldPoints;
        var cells = corner.Frame.Inset(leading: sizes.Inset, trailing: sizes.Inset + corner.EndInset) with {
            Y = y,
            Height = LayoutPieceKind.FieldPoints
        };
        rows.Add(new(row.Id, cells));
        StandRow(row, new(LayoutForm.Row, InSide: false, grid, cells));
    }

    /// The room above and below a row's fields in the band of a bar's first
    /// row.
    private static double BarRowInset => (LayoutEdge.UnitDepth - LayoutPieceKind.FieldPoints) / 2;

    /// How far below the middle of a band `height` tall along the window's top
    /// its row stands, on the line of the window's own buttons.
    private double TitleShift(double height) => editor.TitleLine is { } line ? line - height / 2 : 0;

    #endregion

    #region Actions - Standing Along a Row

    /// Stands `row`'s pieces across its room, as the row fits: none folds into
    /// a menu, and a row that holds more than fits narrows every piece until
    /// it does. Each stands in the row's middle, as tall as it stands there.
    private void StandRow(LayoutRow row, Place place) {
        var pieces = row.Pieces().ToList();
        var entries = pieces.Select(piece => {
            var measure = piece.Component.AcrossMeasure(place.Grid.Facts, place.Lines, column.PinCount, column.ExtensionPins);
            return new LayoutRowFit.Entry(piece.Component, measure.Least, measure.Full, measure.Grows);
        }).ToList();
        var fit = new LayoutRowFit(entries, place.Grid.Gap, folds: false, more: 0, keepsInView: _ => false, keepsInReach: true);
        foreach (var (piece, spot) in pieces.Zip(fit.Fit(place.Reach.Width).Spots)) {
            var height = Sizing(piece, place).FixedHeight ?? LayoutPieceKind.UnitPoints;
            Stand(piece, place, new(place.Reach.X + spot.X, place.Reach.MidY - height / 2, spot.Width, height), spot.IsFolded || spot.IsHidden);
        }
    }

    #endregion

    #region Actions - Sizing

    private void Stand(LayoutPiece piece, Place place, LayoutFrame frame, bool isFolded = false) {
        var grid = place.Grid.Facts;
        var resizing = piece.Component.Resizing(new(place.Form, place.InSide, frame.Width, place.Lines, place.Form.IsAcross ? grid : null,
            place.Form == LayoutForm.Column ? grid : null, place.FirstColumn, Math.Max(column.PinCount, editor.MostPins), column.PinCount,
            editor.PinnedPitch, editor.PinnedGap, column.TabRowPitch, editor.PinRows));
        StandingPiece stood = new(piece.Id, frame, place.Reach, place.Form, place.InSide, place.Grid, place.FirstColumn, place.Columns, place.Lines,
            place.SharesBar, Sizing(piece, place), resizing, Buttons(piece, place, frame), isFolded);
        standing.Add(stood);
        if (piece.Actions is { IsGroup: true } && !isFolded) groups.Add(stood);
    }

    private LayoutPieceSizing Sizing(LayoutPiece piece, Place place) => piece.Component.Sizing(Facts(place, place.Grid));

    /// What sizing a piece that stands as `place` says needs, on the columns
    /// of `grid`.
    private LayoutSizingFacts Facts(Place place, LayoutGrid grid) => new(place.Form, IsHeld: false, grid.Facts, SpansRows: place.Lines > 1,
        place.SharesBar, place.InSide, InEditor: true, PinReach: null, drawing);

    #endregion

    #region Actions - Buttons

    /// Where the buttons `piece` holds in its address field stand in `frame`,
    /// each a square down its middle: those at its start from its edge in, and
    /// those at its end out to its other. None where it is no field, down a
    /// rail, or where its row leaves it only its symbol.
    private IReadOnlyList<StandingButton> Held(LayoutPiece piece, Place place, LayoutFrame frame) {
        if (place.Form.IsRail || (place.Form.IsAcross && frame.Width < Math.Min(LayoutPieceKind.Span(piece.Kind.SideColumns), piece.Kind.MinimumWidth) - 0.5)) return [];
        var (leading, trailing) = ((piece.Holds ?? []).Where(held => held.Leads).ToList(), (piece.Holds ?? []).Where(held => !held.Leads).ToList());
        StandingButton Stood(LayoutHeldButton held, double x) => new(held.Id, new(x, frame.MidY - editor.HeldButton / 2, editor.HeldButton, editor.HeldButton));
        return [
            .. leading.Select((held, index) => Stood(held, frame.X + editor.HeldInset + index * LayoutComponent.HeldButtonReach)),
            .. trailing.Select((held, index) => Stood(held,
                frame.MaxX - editor.HeldInset - editor.HeldButton - (trailing.Count - 1 - index) * LayoutComponent.HeldButtonReach))
        ];
    }

    /// Where the buttons of `piece` stand in `frame`, which they fill however
    /// narrow its row draws it: a group's own, or those an address field holds.
    private IReadOnlyList<StandingButton> Buttons(LayoutPiece piece, Place place, LayoutFrame frame) {
        if (piece.Kind.HoldsButtons) return Held(piece, place, frame);
        if (piece.Actions is not { IsGroup: true } || piece.Component.ControlColumns is not { } columns) return [];
        var gap = place.Grid.Gap;
        var cells = new LayoutGrid(columns, Math.Max(0, (frame.Width - (columns - 1) * gap) / columns), gap);
        return [.. piece.Component.Places(Facts(place, cells), new HashSet<Guid>(), band: 0).Places
            .Select(button => new StandingButton(button.CellId, button.Frame.Offset(frame.X, frame.Y)))];
    }

    /// Where `carried` stands among the pieces stood: its own frame, or the
    /// room its buttons take in the group they went in with; null where
    /// neither does.
    public LayoutFrame? Landing(LayoutPiece carried) {
        if (standing.FirstOrDefault(piece => piece.Id == carried.Id && !piece.IsFolded) is { } alone) return alone.Frame;
        var cells = (carried.Actions?.Cells ?? []).Select(cell => cell.Id).ToHashSet();
        var room = groups.Select(group => group.Buttons.Where(button => cells.Contains(button.CellId)).Select(button => button.Frame).ToList())
            .FirstOrDefault(frames => frames.Count > 0);
        return room?.Aggregate((one, other) => one.Union(other));
    }

    #endregion
}
