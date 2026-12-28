using CrestCore.Contracts;

namespace CrestCore.Application;

/// The button or the group of them under the pointer, which takes another in
/// with it: at the ends of the run they stand in, and where they are as many as
/// a group holds, the piece goes beside them.
internal sealed class ButtonsZone : LayoutZone {
    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) =>
        carried.Pieces.Where(piece => carried.IsOver(piece.Frame)).MinBy(piece => piece.Frame.Width) is { } under
            ? carried.Target(under, under.Frame) : null;

    #endregion
}
