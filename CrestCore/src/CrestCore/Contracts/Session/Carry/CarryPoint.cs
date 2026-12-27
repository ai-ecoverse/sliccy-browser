namespace CrestCore.Contracts;

/// A point in a window, in points from its top-left corner, where a carry's
/// pointer and every frame a platform measures for it stand.
public sealed record CarryPoint(double X, double Y) {
    #region Actions - Reflecting

    /// The point as `LayoutFrame.Reflected` turns the frames it stands among.
    internal CarryPoint Reflected() => this with { X = -X };

    #endregion
}
