using CrestCore.Application;

namespace CrestCore.Contracts;

/// A fresh custom app icon, seeded by `Seed`: a top banner in one of the light tinctures, as Crest's own and the
/// houses' icons start light at the top, never `Top`, the one the icon has now, and the two lower ones Crest's
/// color harmony runs on from it. It reads no state, so a host may ask it without an app.
public sealed record ShuffledAppIcon(BrandColor Top, int Seed) : StandaloneQuery<CustomAppIconColors> {
    #region Actions - Answering

    internal override CustomAppIconColors Answer(StandaloneContext context) {
        BrandColor[] tops = [.. Tincture.Light.Where(color => color != Top)];
        var top = tops[new Random(Seed).Next(tops.Length)];
        return CustomAppIconColors.Fitting([top, .. ColorHarmony.Run(top)]);
    }

    #endregion
}
