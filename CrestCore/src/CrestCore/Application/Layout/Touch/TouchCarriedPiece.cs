using CrestCore.Contracts;

namespace CrestCore.Application;

/// A piece a finger carries over `layout`, which stood as `placement` and
/// `editor` say when it was lifted, so what makes room for it since never moves
/// what lies under the finger. `isNew` says it comes from the tray and stands
/// nowhere yet. It names every place the finger might mean, the likeliest
/// first, and a layout's own rules say which of them takes it.
internal sealed class TouchCarriedPiece(DeviceLayout layout, TouchWindowPlacement placement, TouchEditorFacts editor, LayoutPiece piece, bool isNew,
    CarryPoint pointer) {
    #region Static Variables

    /// The most of a row, at its top and at its bottom, that means a line of
    /// the piece's own beside it.
    private const double RowEdge = 8;
    private const double RowEdgeShare = 0.18;

    /// How much of a button at either end of its run means a place beside it,
    /// rather than one in a group with it.
    private const double BesideShare = 0.25;

    #endregion

    #region Variables

    private readonly TouchGround ground = new(placement, editor);
    private readonly Dictionary<Guid, LayoutFrame> frames =
        editor.Frames.GroupBy(frame => frame.Id).ToDictionary(same => same.Key, same => same.Last().Frame);

    #endregion

    #region Actions - Aiming

    /// The edge the piece goes to, where `held` had it until now.
    public LayoutEdge? Edge(LayoutEdge? held) => ground.Edge(pointer, held);

    /// Where the piece might land over `edge`. Over the tray it leaves the
    /// layout, and anywhere else it has no place.
    public IEnumerable<LayoutTarget> Targets(LayoutEdge? edge) {
        if (edge is null) return !isNew && editor.Tray.Contains(pointer.X, pointer.Y) ? [new LayoutTrayTarget()] : [];
        if (!layout.Region(edge).IsOpen) return [new LayoutOpenEdgeTarget(edge)];
        return edge.IsSide ? DownSide(edge) : AcrossBar(edge);
    }

    /// Down a side: with what lies under the finger, in its row, and on a line
    /// of its own.
    private IEnumerable<LayoutTarget> DownSide(LayoutEdge edge) {
        var lines = layout.Region(edge).Items;
        var isColumn = edge == placement.Column?.Edge;
        var runsAcross = isColumn && ground.ColumnRunsAcross;
        var position = runsAcross ? pointer.X : pointer.Y;
        var own = lines.FirstOrDefault(line => !HoldsOthers(line));
        var lifted = own is not null && Frame(own) is { } from ? TouchSpan.Of(from, runsAcross) : null;
        var boundaries = lines.Where(line => line is LayoutRow || line.Id != piece.Id)
            .Select(line => Frame(line) is { } frame ? TouchSpan.Of(frame, runsAcross).Boundary(lifted) : (double?)null).ToList();
        var index = boundaries.Any(boundary => boundary is not null)
            ? TouchSpan.Index(position, boundaries) : EvenIndex(ground.Room(edge), position, runsAcross, boundaries.Count);
        // A piece that has a row to itself is still in it just before or just
        // after it, where a line of its own would look the same.
        if (own is LayoutRow alone && lines.ToList().IndexOf(own) is var line && (index == line || index == line + 1))
            return [InRow(alone, edge, isUpright: !runsAcross)];
        var onItsOwn = new LayoutColumnTarget(edge, index, Column: null);
        if (isColumn) return [onItsOwn];
        var isRail = ground.Side(edge)?.IsRail ?? layout.Region(edge).IsRail;
        var row = piece.Kind.SharesRows ? lines.OfType<LayoutRow>().FirstOrDefault(IsWithin) : null;
        var within = row is not null ? row.Pieces() : lines.OfType<LayoutPiece>();
        return [.. Among(within, isUpright: isRail), .. row is null ? Array.Empty<LayoutTarget>() : [InRow(row, edge, isUpright: isRail)], onItsOwn];
    }

    /// Across a bar: with what lies under the finger, in its row, or past the
    /// bar in a new one.
    private IEnumerable<LayoutTarget> AcrossBar(LayoutEdge edge) {
        var rows = layout.Region(edge).Items.OfType<LayoutRow>().ToList();
        if (rows.Count == 0) return [new LayoutOpenEdgeTarget(edge)];
        var room = ground.Room(edge);
        var isTop = edge == LayoutEdge.Top;
        var past = isTop ? pointer.Y - room.MaxY : room.Y - pointer.Y;
        if (past > 0 && rows.Count < LayoutEdge.MaximumBarRows && rows.Any(HoldsOthers))
            return [new LayoutNewRowTarget(edge, isTop ? rows.Count : 0)];
        var pitch = TouchPieceSize.BarGrid.Facts.Pitch;
        var start = isTop ? room.MaxY - rows.Count * pitch : room.Y;
        var row = rows[(int)Math.Clamp(Math.Floor((pointer.Y - start) / pitch), 0, rows.Count - 1)];
        return [.. Among(row.Pieces(), isUpright: false), InRow(row, edge, isUpright: false)];
    }

    /// In a group with the button or among the buttons of the address field
    /// under the finger, of `pieces`; or none where it means a place beside
    /// it, or is over neither.
    private IEnumerable<LayoutTarget> Among(IEnumerable<LayoutPiece> pieces, bool isUpright) {
        foreach (var under in pieces) {
            if (under.Id == piece.Id || frames.GetValueOrDefault(under.Id) is not { IsEmpty: false } frame || !frame.Contains(pointer.X, pointer.Y)) continue;
            LayoutTarget? target = under.Kind.HoldsButtons
                ? isUpright ? null : AddressFieldZone.Target(under, frame, HeldButtons(under), piece, pointer)
                : InGroup(under, frame, isUpright);
            if (target is not null) yield return target;
        }
    }

    private IEnumerable<StandingButton> HeldButtons(LayoutPiece field) =>
        (field.Holds ?? []).Where(held => frames.ContainsKey(held.Id)).Select(held => new StandingButton(held.Id, frames[held.Id]));

    /// The place in a group with `under`, whose buttons share `frame` in one
    /// line, or null near its ends, with no room there, or where either is no
    /// button.
    private LayoutGroupTarget? InGroup(LayoutPiece under, LayoutFrame frame, bool isUpright) {
        if (piece.Actions is not { } joining || under.Actions is not { } actions) return null;
        var (along, length) = isUpright ? (pointer.Y - frame.Y, frame.Height) : (pointer.X - frame.X, frame.Width);
        var cells = Math.Max(1, actions.Cells.Count);
        var share = length / cells;
        if (along < share * BesideShare || along > length - share * BesideShare) return null;
        var index = actions.Cells.Count == 0 ? 0 : (int)Math.Round(along / share, MidpointRounding.AwayFromZero);
        return actions.Joined(joining, index, actions.Split) is null ? null : new(under.Id, index, actions.Split);
    }

    /// The place in `row` the finger is over.
    private LayoutRowTarget InRow(LayoutRow row, LayoutEdge edge, bool isUpright) {
        var lifted = row.Items.Any(item => item.Id == piece.Id) && frames.TryGetValue(piece.Id, out var from) ? TouchSpan.Of(from, !isUpright) : null;
        var boundaries = row.Items.Where(item => item.Id != piece.Id)
            .Select(item => frames.TryGetValue(item.Id, out var frame) ? TouchSpan.Of(frame, !isUpright).Boundary(lifted) : (double?)null).ToList();
        return new(edge, row.Id, TouchSpan.Index(isUpright ? pointer.Y : pointer.X, boundaries));
    }

    #endregion

    #region Actions - Measuring

    /// The place among `count` others that share `room` evenly, as the system's
    /// column may not say where its buttons are.
    private static int EvenIndex(LayoutFrame room, double position, bool runsAcross, int count) {
        var (start, length) = runsAcross ? (room.X, room.Width) : (room.Y, room.Height);
        return (int)Math.Clamp(Math.Floor((position - start) / Math.Max(length, 1) * (count + 1)), 0, count);
    }

    private static IEnumerable<LayoutItem> Entries(LayoutItem line) => line is LayoutRow row ? row.Items : [line];

    private bool HoldsOthers(LayoutItem line) => Entries(line).Any(item => item.Id != piece.Id);

    /// Where `line` is drawn, or null where nothing of it is.
    private LayoutFrame? Frame(LayoutItem line) => Entries(line).Select(item => frames.GetValueOrDefault(item.Id)).OfType<LayoutFrame>()
        .Aggregate((LayoutFrame?)null, (all, next) => all?.Union(next) ?? next);

    /// Whether the finger lies well within `row`, rather than between two
    /// lines.
    private bool IsWithin(LayoutRow row) {
        if (Frame(row) is not { } frame) return false;
        var edge = Math.Min(RowEdge, frame.Height * RowEdgeShare);
        return pointer.Y >= frame.Y + edge && pointer.Y <= frame.MaxY - edge;
    }

    #endregion
}
