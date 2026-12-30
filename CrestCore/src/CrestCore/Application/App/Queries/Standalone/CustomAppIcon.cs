using CrestCore.Application;

namespace CrestCore.Contracts;

/// The app icon a person colors themselves: Crest's own, its banners in the first three of `Banners` from the
/// top down, or in Crest's butter, coral and sky with fewer. It reads no state, so a host may ask it without
/// an app.
public sealed record CustomAppIcon(IReadOnlyList<BrandColor> Banners) : StandaloneQuery<CustomAppIconColors> {
    #region Static Variables

    /// The banners of Crest's own mark, top to bottom.
    private static readonly IReadOnlyList<BrandColor> CrestBanners =
        [DesignBrandPalette.Butter.Brand, DesignBrandPalette.Coral.Brand, DesignBrandPalette.Sky.Brand];

    #endregion

    #region Actions - Answering

    internal override CustomAppIconColors Answer(StandaloneContext context) => CustomAppIconColors.Fitting(
        Banners.Count < CrestBanners.Count ? CrestBanners : [.. Banners.Take(CrestBanners.Count)]);

    #endregion
}
