namespace CrestCore.Contracts;

/// Chooses a new crest and colors afresh from the parts More Customization offers, seeded by
/// <see cref="Seed"/>: a dark tincture for the Background, a light one for the Accent, each sometimes
/// running on into its harmony partner, and the crest in the Space's colors.
public sealed record ShuffleEdit(int Seed) : SpaceLookEdit {
    #region Static Variables

    private const double DarkLuminanceCeiling = 0.3;
    private const double GradientAngleStep = 45;
    private const int GradientAngleSteps = 8;

    private static readonly IReadOnlyList<BrandColor> DarkTinctures =
        [.. Tincture.All.Select(tincture => tincture.Color).Where(color => color.EncodedLuminance < DarkLuminanceCeiling)];

    private static readonly IReadOnlyList<CrestFieldDivision> OfferedDivisions =
        [.. CrestFieldDivision.Offered.Where(division => division != CrestFieldDivision.Plain)];

    private static readonly IReadOnlyList<CrestOrdinary> OfferedOrdinaries =
        [.. CrestOrdinary.Offered.Where(ordinary => ordinary != CrestOrdinary.None)];

    private static readonly IReadOnlyList<CrestSymbol> OfferedSymbols =
        [.. CrestSymbol.All.Where(symbol => symbol.IsOffered)];

    private static readonly IReadOnlyList<CrestChargeLayout> MultiLayouts =
        [CrestChargeLayout.Paired, CrestChargeLayout.Trio];

    #endregion

    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) {
        Random random = new(Seed);
        var dark = Pick(random, DarkTinctures);
        var light = Pick(random, Tincture.Light);
        var crest = look.Crest with {
            Backplate = Pick(random, CrestBackplate.Offered),
            FieldDivision = Chance(random, 0.5) ? CrestFieldDivision.Plain : Pick(random, OfferedDivisions),
            Ordinary = Chance(random, 0.5) ? CrestOrdinary.None : Pick(random, OfferedOrdinaries),
            Symbol = Pick(random, OfferedSymbols),
            Charge = null,
            ChargeLayout = Chance(random, 0.75) ? CrestChargeLayout.Single : Pick(random, MultiLayouts),
            Trim = Pick(random, CrestTrim.Offered)
        };
        crest = Pick(random, CrestFinishChoice.All).Applying(crest);
        return (look with { IconStyle = SpaceIconStyle.LayeredCrest, Crest = crest })
            .FollowingSpaceColors()
            .WearingPattern(SpaceBannerPattern.Solid)
            .WithBackgroundFill(Run(random, dark))
            .WithAccentFill(Run(random, light)) with { HasCustomAppearance = true };
    }

    private static bool Chance(Random random, double odds) => random.NextDouble() < odds;

    private static T Pick<T>(Random random, IReadOnlyList<T> choices) => choices[random.Next(choices.Count)];

    private static ColorFill Run(Random random, BrandColor color) => Chance(random, 0.5)
        ? new([color, ColorHarmony.Run(color)[0]], SpaceGradientKind.Linear, random.Next(GradientAngleSteps) * GradientAngleStep)
        : ColorFill.Of(color);

    #endregion
}
