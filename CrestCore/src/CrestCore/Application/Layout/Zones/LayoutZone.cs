using CrestCore.Contracts;

namespace CrestCore.Application;

/// A place of a layout in its editor that takes a piece carried over it. Each
/// kind of place says what the pointer is over there, and where in it the
/// piece lands.
internal abstract class LayoutZone {
    #region Abstract Methods

    /// Where `carried` lands with its pointer here, or null where the pointer
    /// is not over this zone, or the zone takes no such piece.
    public abstract LayoutTarget? Target(CarriedPiece carried);

    #endregion

    #region Actions - Making

    /// Every zone of the layout `carried` is carried over, the more particular
    /// before those they stand on: a closed edge's grip, a corner's handle, the
    /// buttons under the pointer, a corner of its own, an address field's ends,
    /// then each edge, and last the tray.
    public static IEnumerable<LayoutZone> Of(CarriedPiece carried) {
        var (layout, standing) = (carried.Layout, carried.Standing);
        var page = new EditorPage(standing.Window.Stage.Page, carried.Facts.Width);
        return [
            .. standing.Openings.Where(opening => !layout.Region(opening.Edge).IsOpen).Select(opening => new ClosedEdgeZone(opening)),
            .. standing.Window.Corners.Where(corner => !layout.Corner(corner.Corner).Owner.HoldsPieces).Select(corner => new CornerHandleZone(corner)),
            new ButtonsZone(),
            .. standing.Window.Corners.Where(corner => corner.Owner.HoldsPieces).Select(corner => new CornerZone(corner)),
            .. carried.Pieces.Where(piece => layout.Piece(piece.Id)?.Kind.HoldsButtons == true).Select(field => new AddressFieldZone(field)),
            .. layout.Regions.SelectMany(region => standing.Window.Edges.Where(edge => edge.Edge == region.Edge && !edge.Frame.IsEmpty)
                .Select(edge => region.Edge.IsSide ? new SideZone(region, edge.Frame) : (LayoutZone)new BarZone(region, edge.Frame, page.Band))),
            new TrayZone(standing.Tray)
        ];
    }

    #endregion
}
