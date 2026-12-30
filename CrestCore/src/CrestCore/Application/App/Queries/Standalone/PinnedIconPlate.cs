using CrestCore.Application;

namespace CrestCore.Contracts;

/// The plate a pinned tab's icon lies on where its selection would hide it: where none of the `Prominent` colors
/// the icon is seen in (`FaviconColors`) stands apart from `Ground`, the color the selection lays under it, as a
/// white icon does not on a white selection, nor a yellow one on its own yellow tint. It reads no state, so a host
/// may ask it without an app.
public sealed record PinnedIconPlate(IReadOnlyList<TabIconAccent> Prominent, BrandColor Ground) : StandaloneQuery<IconPlate> {
    #region Static Variables

    /// The least WCAG contrast between a color of the icon and its ground at which the color stands apart: below it
    /// the two are nearly one lightness, as black is on charcoal.
    private const double LeastContrast = 1.5;

    /// The least distance in OKLab between a color of the icon and its ground at which the color stands apart: below
    /// it the two look nearly the same, as white does on light gray, while a colored icon on its own paler tint stays
    /// apart by its hue.
    private const double LeastDistance = 0.15;

    #endregion

    #region Actions - Answering

    /// The plate takes the tone farther from the color the icon is mostly seen in.
    internal override IconPlate Answer(StandaloneContext context) {
        if (Prominent.Count == 0 || Prominent.Any(color => StandsApart(color.Color))) return new(Text: null);
        double main = Prominent[0].Color.WcagLuminance;
        double overCharcoal = BrandColor.Contrast(main, DesignBrandTheme.Surface.Dark.Brand.WcagLuminance);
        double overPaper = BrandColor.Contrast(main, DesignBrandTheme.Surface.Light.Brand.WcagLuminance);
        return new(overCharcoal >= overPaper ? SpaceTextTone.Light : SpaceTextTone.Dark);
    }

    /// Whether `color` can be told from the ground, by its lightness and by how it looks.
    private bool StandsApart(BrandColor color) => BrandColor.Contrast(color.WcagLuminance, Ground.WcagLuminance) >= LeastContrast
        && PerceptualColor.Distance(color, Ground) >= LeastDistance;

    #endregion
}

/// The plate under an icon, by the tone text would read in over it: light over charcoal and dark over paper, or
/// none where the icon needs no plate.
public sealed record IconPlate(SpaceTextTone? Text);
