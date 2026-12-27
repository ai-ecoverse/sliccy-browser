using CrestCore.Contracts;

namespace CrestCore.Application;

/// A piece a person carries over the layout `Layout`, which stood in its
/// editor as `Standing` says, in the window `Facts` give on `Columns`, when they picked the
/// piece up. The room the others make for it since never moves what lies under
/// the pointer, so it doesn't hunt back and forth between two places. `Grab` is
/// how far across the piece the pointer holds it, a part of its width, and
/// `Previous` the buttons it last aimed in with, where any.
internal sealed record CarriedPiece(
    DeviceLayout Layout, WindowFacts Facts, LayoutColumns Columns, StandingLayout Standing, LayoutPiece Piece, double Grab, CarryPoint Pointer, LayoutGroupTarget? Previous) {
    #region Variables

    /// Every piece in sight, in the order the editor draws them.
    public IEnumerable<StandingPiece> Pieces => Standing.Pieces.Where(piece => !piece.IsFolded);

    #endregion

    #region Actions - Aiming

    /// Where the piece lands, or null where the pointer is over nothing.
    public LayoutTarget? Target() => LayoutZone.Of(this).Select(zone => zone.Target(this)).FirstOrDefault(target => target is not null);

    /// Where the piece goes in with the buttons of `into`, which draws at
    /// `frame` now, or null where it goes beside them, or either is no button.
    public LayoutGroupTarget? Target(StandingPiece into, LayoutFrame frame) => Layout.Piece(into.Id) is { } group
        ? new AimLayoutGroup(group, frame, into.Form, into.SharesBar && into.Lines < LayoutEdge.MaximumBarRows, Piece, Pointer,
            ReadsRightToLeft: false, Previous).Target()
        : null;

    /// The place among `row`'s pieces before the first whose middle lies past
    /// the pointer along it, across a bar or a side and down a rail, counted
    /// once the piece is lifted out.
    public int Index(IEnumerable<LayoutItem> row) => row.Count(item => item.Id != Piece.Id && Pieces.FirstOrDefault(piece => piece.Id == item.Id) is { } stood
        && (stood.Form.IsAcross ? Pointer.X > stood.Frame.MidX : Pointer.Y > stood.Frame.MidY));

    /// Where the row `id` stands, or null where it doesn't.
    public LayoutFrame? Row(Guid id) => Standing.Rows.FirstOrDefault(row => row.Id == id)?.Frame;

    /// Whether the pointer is over `frame`.
    public bool IsOver(LayoutFrame frame) => frame.Contains(Pointer.X, Pointer.Y);

    #endregion
}
