using CrestCore.Contracts;

namespace CrestCore.Application;

/// A corner of its own, `corner`, which takes a piece among those in its row.
internal sealed class CornerZone(LayoutCornerPlacement corner) : LayoutZone {
    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) => carried.IsOver(corner.Frame)
        ? new LayoutCornerTarget(corner.Corner, carried.Index(carried.Layout.Corner(corner.Corner).Items)) : null;

    #endregion
}
