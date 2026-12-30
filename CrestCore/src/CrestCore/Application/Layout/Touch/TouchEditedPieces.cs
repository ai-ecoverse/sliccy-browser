using CrestCore.Contracts;

namespace CrestCore.Application;

/// Stands the pieces of `layout` in the editor of a window arranged by touch,
/// each where the platform measured it, with the form it has there and the
/// sizes a person may give it.
internal sealed class TouchEditedPieces(DeviceLayout layout, TouchWindowPlacement placement, TouchWindowFacts facts, TouchEditorFacts editor) {
    #region Types

    /// How a piece stands where an edge puts it: its form, whether in a side,
    /// the columns there, the room its row or its side spans, whether it shares
    /// a bar with another row, and the first of a wide side's columns it stands
    /// over and how many.
    private sealed record Place(LayoutForm Form, bool InSide, LayoutGrid Grid, LayoutFrame Reach, bool SharesBar = false, int FirstColumn = 0,
        int Columns = 0);

    #endregion

    #region Variables

    private readonly TouchGround ground = new(placement, editor);
    private readonly Dictionary<Guid, LayoutFrame> frames = editor.Frames.GroupBy(frame => frame.Id).ToDictionary(same => same.Key, same => same.Last().Frame);
    private readonly Dictionary<Guid, TouchPieceSizing> sizings = placement.Sizings.GroupBy(sizing => sizing.PieceId)
        .ToDictionary(same => same.Key, same => same.Last());
    private readonly List<StandingPiece> standing = [];
    private readonly List<StandingRow> rows = [];

    #endregion

    #region Actions - Standing

    public StandingTouchLayout Stand() {
        foreach (var side in new[] { placement.Sidebar, placement.OtherSide }.OfType<TouchSidePlacement>()) StandSide(side);
        foreach (var bar in new[] { placement.Top, placement.Bottom }.OfType<TouchBarPlacement>()) StandBar(bar);
        if (placement.Column is { } column) StandColumn(column);
        return new(placement, standing, rows);
    }

    private void StandSide(TouchSidePlacement side) {
        var room = new Place(side.IsRail ? LayoutForm.Rail : LayoutForm.Column, InSide: true, side.Grid, ground.Reach(side.Edge));
        foreach (var place in new LayoutSideColumn(layout.Region(side.Edge).Items, side.Grid.Count, side.IsRail).Placed().SelectMany(line => line)) {
            if (place.Item is LayoutRow row) StandRow(row, side.IsRail ? room : room with { Form = LayoutForm.Row });
            else foreach (var piece in place.Item.Pieces()) Stand(piece, room with { FirstColumn = place.First, Columns = place.Columns });
        }
    }

    private void StandBar(TouchBarPlacement bar) {
        var lines = layout.Region(bar.Edge).Items.OfType<LayoutRow>().ToList();
        var room = new Place(LayoutForm.Row, InSide: false, TouchPieceSize.BarGrid, ground.Reach(bar.Edge), SharesBar: lines.Count > 1);
        foreach (var row in lines) StandRow(row, room);
    }

    /// The system's column stands its buttons itself, one in a cell.
    private void StandColumn(TouchColumnPlacement column) {
        var room = new Place(LayoutForm.Rail, InSide: true, new(1, TouchLayoutSizes.Button, TouchLayoutSizes.SideGap), ground.Room(column.Edge));
        foreach (var item in layout.Region(column.Edge).Items)
            if (item is LayoutRow row) StandRow(row, room);
            else foreach (var piece in item.Pieces()) Stand(piece, room);
    }

    /// Stands `row`, whose pieces reach across the room of its edge, as deep as
    /// they are drawn.
    private void StandRow(LayoutRow row, Place room) {
        var pieces = row.Pieces().ToList();
        if (pieces.Select(piece => frames.GetValueOrDefault(piece.Id)).OfType<LayoutFrame>().Aggregate((LayoutFrame?)null, (all, next) => all?.Union(next) ?? next) is not { } drawn) {
            foreach (var piece in pieces) Stand(piece, room);
            return;
        }
        var band = room.Reach with { Y = drawn.Y, Height = drawn.Height };
        rows.Add(new(row.Id, band));
        foreach (var piece in pieces) Stand(piece, room.Form.IsRail ? room : room with { Reach = band });
    }

    private void Stand(LayoutPiece piece, Place place) {
        var frame = frames.GetValueOrDefault(piece.Id);
        var grid = place.Grid.Facts;
        var resizing = new TouchPieceSize(piece).Resizing(new(place.Form, place.InSide, frame?.Width ?? 0, Lines: 1,
            place.Form.IsAcross ? grid : null, place.Form == LayoutForm.Column ? grid : null, place.FirstColumn,
            Math.Max(facts.PinnedTabs, editor.MostPins), facts.PinnedTabs, editor.PinnedPitch, editor.PinnedGap,
            TouchLayoutSizes.Button + TouchLayoutSizes.LineGap, editor.PinRows));
        standing.Add(new(piece.Id, frame ?? LayoutFrame.Zero, place.Reach, place.Form, place.InSide, place.Grid, place.FirstColumn, place.Columns,
            Lines: 1, place.SharesBar, Sizing(piece), resizing, frame is null ? [] : Buttons(piece, place, frame), IsFolded: frame is null));
    }

    /// The size a person gave it, or nothing of one that stands as large as
    /// what it holds.
    private LayoutPieceSizing Sizing(LayoutPiece piece) => sizings.GetValueOrDefault(piece.Id) is { } sized
        ? new(FixedWidth: null, sized.Width, sized.LeastWidth, sized.GrowsAcross, sized.GrowsDown, FixedHeight: null, sized.Height, LeastHeight: null)
        : new(null, null, null, GrowsAcross: false, GrowsDown: false, null, null, null);

    #endregion

    #region Actions - Buttons

    /// Where the buttons of `piece` stand: those of a group in one line, an
    /// even share of its frame each, and those an address field holds where the
    /// platform measured them.
    private IReadOnlyList<StandingButton> Buttons(LayoutPiece piece, Place place, LayoutFrame frame) {
        if (piece.Actions is not { IsGroup: true, Cells: { Count: > 0 } cells })
            return [.. (piece.Holds ?? []).Where(held => frames.ContainsKey(held.Id)).Select(held => new StandingButton(held.Id, frames[held.Id]))];
        var gap = place is { Form.IsAcross: true, InSide: false } ? TouchLayoutSizes.BarGap : TouchLayoutSizes.SideGap;
        double Share(double length) => Math.Max(0, (length - (cells.Count - 1) * gap) / cells.Count);
        var (width, height) = (Share(frame.Width), Share(frame.Height));
        return [.. cells.Select((cell, at) => new StandingButton(cell.Id, place.Form.IsAcross
            ? frame with { X = frame.X + at * (width + gap), Width = width } : frame with { Y = frame.Y + at * (height + gap), Height = height }))];
    }

    #endregion
}
