namespace CrestCore.Contracts;

/// An sRGB color in whole 8-bit channels, from 0 through 255.
public sealed record DesignRgb(
    /// The red channel, from 0 through 255.
    int Red,
    /// The green channel, from 0 through 255.
    int Green,
    /// The blue channel, from 0 through 255.
    int Blue) {
    #region Variables

    /// The color as a Space's look and a Settings tile hold one.
    internal BrandColor Brand => new(Red / 255.0, Green / 255.0, Blue / 255.0);

    #endregion
}
