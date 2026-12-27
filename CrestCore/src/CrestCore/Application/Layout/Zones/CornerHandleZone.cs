using CrestCore.Contracts;

namespace CrestCore.Application;

/// The handle on the inner tip of `corner`, which holds nothing of its own: a
/// piece let go near it makes it a corner of its own.
internal sealed class CornerHandleZone(LayoutCornerPlacement corner) : LayoutZone {
    #region Static Variables

    /// How near the handle a piece lands in the corner.
    private const double Reach = 20;

    #endregion

    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) =>
        double.Hypot(carried.Pointer.X - corner.Tip.X, carried.Pointer.Y - corner.Tip.Y) <= Reach ? new LayoutCornerHandleTarget(corner.Corner) : null;

    #endregion
}
