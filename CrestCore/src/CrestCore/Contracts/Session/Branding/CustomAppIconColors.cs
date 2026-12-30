namespace CrestCore.Contracts;

/// The three banners of a custom app icon, top to bottom: as `Picked`, and as they lie on Crest's `Light` and
/// `Dark` tiles. A host keeps all three, since what draws the icon while Crest is closed has no core to ask.
public sealed record CustomAppIconColors(IReadOnlyList<BrandColor> Picked, IReadOnlyList<BrandColor> Light,
    IReadOnlyList<BrandColor> Dark) {
    #region Static Variables

    /// The lightest a banner may be on the light tile, in OKLCH lightness: the cream sits near 0.95 and Crest's
    /// butter, its lightest banner, a step of 0.10 below.
    private const double LightestOnLight = 0.85;

    /// How much lighter a banner is on the dark tile, as the houses' icons are, and the darkest and lightest it
    /// may be there: clear of the near-black, and short of losing its hue.
    private const double DarkLift = 0.05;
    private const double DarkestOnDark = 0.48;
    private const double LightestOnDark = 0.93;

    #endregion

    #region Actions - Fitting

    /// `banners` with each fitted to both tiles. The fit always starts from the picked colors, so fitting them
    /// again never wears the picks down.
    internal static CustomAppIconColors Fitting(IReadOnlyList<BrandColor> banners) =>
        new(banners, [.. banners.Select(ClearOfLightTile)], [.. banners.Select(LiftedForDarkTile)]);

    /// `color` no lighter than keeps a banner from washing into the cream tile.
    private static BrandColor ClearOfLightTile(BrandColor color) {
        var perceived = color.Perceived;
        return perceived.Lightness > LightestOnLight ? AtLightness(perceived, LightestOnLight) : color;
    }

    /// `color` a step lighter for the dark tile.
    private static BrandColor LiftedForDarkTile(BrandColor color) {
        var perceived = color.Perceived;
        return AtLightness(perceived, Math.Clamp(perceived.Lightness + DarkLift, DarkestOnDark, LightestOnDark));
    }

    /// The color `perceived` is at another lightness, its chroma and hue kept.
    private static BrandColor AtLightness(PerceptualColor perceived, double lightness) =>
        new PerceptualColor(lightness, perceived.Chroma, perceived.Hue).Color;

    #endregion
}
