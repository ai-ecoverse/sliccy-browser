using CrestCore.Contracts;

namespace CrestCore.Application;

/// The editor's own controls, at `tray`: a piece let go there leaves the
/// layout.
internal sealed class TrayZone(LayoutFrame tray) : LayoutZone {
    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) => carried.IsOver(tray) ? new LayoutTrayTarget() : null;

    #endregion
}
