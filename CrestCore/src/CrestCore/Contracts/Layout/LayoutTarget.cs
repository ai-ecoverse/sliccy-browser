using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where a piece lands in a layout: down a side's column, beside what stands
/// on a line there, into a row, in a new row of a bar, on an edge that is
/// closed, in a corner or on its handle, in a group with another button, among
/// the buttons the address field holds, or in the tray, which takes it out. Each target puts a piece in its
/// place itself, so an editor names one and the layout does the rest.
[ContractUnion(HasVisitor = true)]
public abstract record LayoutTarget {
    #region Variables

    /// The edge a piece lands along here, or null where it goes in a corner,
    /// in with other buttons or out of the layout.
    internal virtual LayoutEdge? Along => null;

    /// The corner a piece lands in here, or null anywhere else.
    internal virtual LayoutCorner? Into => null;

    #endregion

    #region Abstract Methods

    /// `layout` with `piece`, which stands nowhere in it, at this target,
    /// sized as it starts here from how it `stood` before; or null where the
    /// layout no longer has this target.
    internal abstract DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood);

    #endregion

    #region Actions - Placing

    /// The buttons of `group` with the one taken out of it, `cell`, back in it
    /// here, or null where this target puts it anywhere else.
    internal virtual LayoutActions? Returning(LayoutPiece group, Guid cell) => null;

    /// `piece` sized as it starts in a row, from how it `stood` before.
    private protected static LayoutPiece InRow(LayoutPiece piece, LayoutEditRoom room, LayoutStanding stood) =>
        piece.Component.Landing(new(InSideColumn: false, InRail: false, stood.Cells, SideWidth: null, stood.InSideColumn), room);

    #endregion
}

/// Down the side along `Edge`'s column, before the item at `Index`. Given a
/// `Column` of a wide side, a piece stands on a line of its own, its leading
/// edge as near that column as its width lets it; given none, it stands
/// where the items' order puts it.
public sealed record LayoutColumnTarget(LayoutEdge Edge, int Index, int? Column) : LayoutTarget {
    #region Variables

    internal override LayoutEdge? Along => Edge;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        var region = layout.Region(Edge);
        var width = room.Width(region, stood.Before);
        var placed = piece.Component.Landing(
            new(InSideColumn: !piece.Kind.IsControl, region.IsRail, stood.Cells, width, stood.InSideColumn), room);
        LayoutItem item = piece.Kind.IsControl ? new LayoutRow(Guid.NewGuid(), [placed]) : placed;
        if (region.IsRail || Column is not { } column)
            return layout.Revising(Edge, region => region with { Items = DeviceLayout.Inserting(region.Items, item, Index) });
        var lines = new LayoutSideArrangement(region.Items, room.ColumnCount(width));
        lines.Stand(item, Index, column);
        return layout.Revising(Edge, region => region with { Items = lines.Items() });
    }

    #endregion
}

/// Beside what stands on the line that holds the item `ItemId`, down the
/// wide side along `Edge`: over the columns nothing stands on under the
/// pointer, which is over the column `Over`, its leading edge as near
/// `Column` as they let it. A button beside pieces one row tall makes the
/// line a row. Where the line has no room, the piece stands on a line of its
/// own before the item at `Index`, as a column target puts it.
public sealed record LayoutLineTarget(LayoutEdge Edge, Guid ItemId, int Index, int Column, int Over) : LayoutTarget {
    #region Variables

    internal override LayoutEdge? Along => Edge;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        // The line as it stood, so a piece that came off it finds the others
        // where they were.
        var region = (stood.InSideColumn ? stood.Before : layout).Region(Edge);
        var width = room.Width(region, stood.Before);
        var lines = new LayoutSideArrangement(region.Items, room.ColumnCount(width));
        lines.Lift(piece.Id);
        bool Stands() => piece.Kind.IsControl
            ? lines.StandInRow(ItemId, InRow(piece, room, stood), Over)
            : lines.StandBeside(ItemId,
                piece.Component.Landing(new(InSideColumn: true, InRail: false, stood.Cells, width, stood.InSideColumn), room), Column, Over);
        return !region.IsRail && Stands()
            ? layout.Revising(Edge, region => region with { Items = lines.Items() })
            : new LayoutColumnTarget(Edge, Index, Column).Receiving(piece, layout, room, stood);
    }

    #endregion
}

/// Into the row `RowId` of the edge along `Edge`, before the piece at
/// `Index`.
public sealed record LayoutRowTarget(LayoutEdge Edge, Guid RowId, int Index) : LayoutTarget {
    #region Variables

    internal override LayoutEdge? Along => Edge;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        var rows = layout.Region(Edge).Items.OfType<LayoutRow>().ToList();
        if (rows.FirstOrDefault(row => row.Id == RowId) is not { } into) return null;
        var placed = InRow(piece, room, stood);
        // One that took both rows of a bar keeps them at either end of the
        // first of two, where the bar draws such pieces.
        if (piece.SpansBarRows && !Edge.IsSide && rows.Count == LayoutEdge.MaximumBarRows && into == rows[0]
            && (into.Items.Take(Index).All(Spans) || into.Items.Skip(Index).All(Spans)))
            placed = placed with { Breadth = piece.Breadth };
        return layout.Revising(Edge, region => region with {
            Items = [.. region.Items.Select(item => item == into ? into with { Items = DeviceLayout.Inserting(into.Items, placed, Index) } : item)],
        });
    }

    private static bool Spans(LayoutItem item) => item is LayoutPiece { SpansBarRows: true };

    #endregion
}

/// A new row of the bar along `Edge`, before the row at `Index`.
public sealed record LayoutNewRowTarget(LayoutEdge Edge, int Index) : LayoutTarget {
    #region Variables

    internal override LayoutEdge? Along => Edge;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        return layout.Revising(Edge, region => {
            var items = DeviceLayout.Inserting(region.Items, new LayoutRow(Guid.NewGuid(), [InRow(piece, room, stood)]), Index);
            return region with { Items = items, Extent = items.Count };
        });
    }

    #endregion
}

/// The edge along `Edge`, wherever there is room along it: opened to hold the
/// piece while it is closed, a side at the standard width, the piece alone
/// down it, or a bar one row tall; and after all it holds while it is open,
/// down a side's column or in a bar's last row.
public sealed record LayoutOpenEdgeTarget(LayoutEdge Edge) : LayoutTarget {
    #region Variables

    internal override LayoutEdge? Along => Edge;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        if (stood.Before.Region(Edge) is { IsOpen: true } open) return End(open).Receiving(piece, layout, room, stood);
        var alone = Edge.IsSide && !piece.Kind.IsControl;
        var extent = Edge.IsSide ? LayoutEdge.StandardSideWidth : 1;
        var placed = piece.Component.Landing(new(alone, InRail: false, stood.Cells, extent, stood.InSideColumn), room);
        LayoutItem item = alone ? placed : new LayoutRow(Guid.NewGuid(), [placed]);
        return layout.Revising(Edge, region => region with { Items = [item], Extent = extent });
    }

    /// After all `open`, the edge as it stands, holds.
    private LayoutTarget End(LayoutRegion open) => !Edge.IsSide && open.Items.OfType<LayoutRow>().LastOrDefault() is { } last
        ? new LayoutRowTarget(Edge, last.Id, last.Items.Count) : new LayoutColumnTarget(Edge, open.Items.Count, Column: null);

    #endregion
}

/// The corner `Corner`, made one of its own if it isn't, before the piece
/// at `Index`.
public sealed record LayoutCornerTarget(LayoutCorner Corner, int Index) : LayoutTarget {
    #region Variables

    internal override LayoutCorner? Into => Corner;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        return layout.Giving(Corner, LayoutCornerOwner.Own).Revising(Corner,
            corner => corner with { Items = DeviceLayout.Inserting(corner.Items, InRow(piece, room, stood), Index) });
    }

    #endregion
}

/// The handle of the corner `Corner`: the corner made one of its own, the
/// piece after whatever it holds then, the side's window buttons included
/// where they come with it.
public sealed record LayoutCornerHandleTarget(LayoutCorner Corner) : LayoutTarget {
    #region Variables

    internal override LayoutCorner? Into => Corner;

    #endregion

    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        var own = layout.Giving(Corner, LayoutCornerOwner.Own);
        return new LayoutCornerTarget(Corner, own.Corner(Corner).Items.Count).Receiving(piece, own, room, stood);
    }

    #endregion
}

/// In a group with the button or buttons of the piece `PieceId`, before the
/// one at `Index`, the group divided as `Split` says. A button taken out of
/// that group goes back in it here, at `Index` among the others. Only buttons
/// go in, and no more than a group holds: anything else, a group that holds
/// none, and a button too many land beside the piece.
public sealed record LayoutGroupTarget(Guid PieceId, int Index, LayoutSplit Split) : LayoutTarget {
    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        if (layout.Pieces().FirstOrDefault(placed => placed.Id == PieceId) is not { } group) return null;
        return piece.Actions is { } joining && group.Actions?.Joined(joining, Index, Split) is { } joined
            ? layout.Resizing(group.Grouping(joined))
            : layout.Beside(PieceId)?.Receiving(piece, layout, room, stood);
    }

    internal override LayoutActions? Returning(LayoutPiece group, Guid cell) =>
        group.Id == PieceId && group.Actions is { } actions ? actions.Reordering(cell, Index) with { Split = Split } : null;

    #endregion
}

/// Among the buttons the address field `FieldId` holds: at its start, before
/// the lock, when `Leads`, or else at its end, before the button at `Index`
/// of those already at that end. The button keeps its room there. The
/// layout an edit is made to names each field's buttons, so the field keeps
/// the others.
public sealed record LayoutFieldTarget(Guid FieldId, bool Leads, int Index) : LayoutTarget {
    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) {
        if (layout.Pieces().FirstOrDefault(placed => placed.Id == FieldId) is not { } field || piece.Held(Leads) is not { } held) return null;
        return layout.Resizing(field.Component.Holding(held, Index));
    }

    #endregion
}

/// The tray, which takes the piece out of the layout.
public sealed record LayoutTrayTarget : LayoutTarget {
    #region Actions - Placing

    internal override DeviceLayout? Receiving(LayoutPiece piece, DeviceLayout layout, LayoutEditRoom room, LayoutStanding stood) => layout;

    #endregion
}
