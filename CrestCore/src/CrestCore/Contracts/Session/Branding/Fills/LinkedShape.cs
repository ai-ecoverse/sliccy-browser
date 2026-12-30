namespace CrestCore.Contracts;

/// The `Colors` of a gradient as they stood when its linked colors began to move together. Every linked
/// move turns and scales them as a whole from here rather than from the last move, so the gradient keeps
/// its shape however far a drag goes: a color that reaches the rim, black or white on the way comes back
/// to its own place, and rounding never adds up.
public sealed record LinkedShape(IReadOnlyList<BrandColor> Colors) {
    #region Actions - Turning

    /// The colors with the one at `place` moved to `color` and the rest orbiting with it.
    internal IReadOnlyList<BrandColor> Moving(int place, BrandColor color) {
        ColorWheelPoint from = new(Colors[place]), to = new(color);
        return [.. Colors.Select((each, at) => at == place ? color : new ColorWheelPoint(each).Orbiting(from, to).Color)];
    }

    #endregion
}
