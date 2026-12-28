namespace CrestCore.Contracts;

/// How the device's accessibility settings change how strongly a Space's banner draws. Less
/// transparency keeps the colors nearly solid under more of a fade, and more contrast adds to the fade.
/// A platform finds the one its device asks for by its two facts.
public sealed class BannerSetting {
    #region Static Variables

    /// The least strength and readability fade a banner keeps while transparency is reduced.
    private const double SolidField = 0.85;
    private const double SolidFade = 0.42;

    /// How much more of a veil increased contrast lays over a banner.
    private const double ContrastBonus = 0.1;

    /// The banner as its look sets it.
    public static readonly BannerSetting Standard = new(name: "standard", reducesTransparency: false, increasesContrast: false,
        minimumField: 0, minimumFade: 0, bonus: 0);

    /// Reduced transparency alone.
    public static readonly BannerSetting ReducedTransparency = new(name: "reducedTransparency", reducesTransparency: true,
        increasesContrast: false, minimumField: SolidField, minimumFade: SolidFade, bonus: 0);

    /// Increased contrast alone.
    public static readonly BannerSetting IncreasedContrast = new(name: "increasedContrast", reducesTransparency: false,
        increasesContrast: true, minimumField: 0, minimumFade: 0, bonus: ContrastBonus);

    /// Reduced transparency and increased contrast together.
    public static readonly BannerSetting Both = new(name: "both", reducesTransparency: true, increasesContrast: true,
        minimumField: SolidField, minimumFade: SolidFade, bonus: ContrastBonus);

    public static IReadOnlyList<BannerSetting> All { get; } = [Standard, ReducedTransparency, IncreasedContrast, Both];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether the device reduces transparency.
    public bool ReducesTransparency { get; }

    /// Whether the device increases contrast.
    public bool IncreasesContrast { get; }

    private readonly double minimumField;
    private readonly double minimumFade;
    private readonly double bonus;

    #endregion

    #region Constructors

    private BannerSetting(string name, bool reducesTransparency, bool increasesContrast, double minimumField, double minimumFade,
        double bonus) {
        Name = name;
        ReducesTransparency = reducesTransparency;
        IncreasesContrast = increasesContrast;
        this.minimumField = minimumField;
        this.minimumFade = minimumFade;
        this.bonus = bonus;
    }

    #endregion

    #region Actions - Lookup

    public static BannerSetting? Named(string? name) => All.FirstOrDefault(setting => setting.Name == name);

    #endregion

    #region Actions - Drawing

    /// How strongly `look`'s banner draws while the device is set this way.
    internal BannerOpacity Over(SpaceBranding look) {
        ArgumentNullException.ThrowIfNull(look);
        return new(this, Field: Math.Max(look.BannerStrength, minimumField),
            Veil: ColorPalette.FadeOverlay(Math.Max(look.ReadabilityFade, minimumFade), bonus));
    }

    #endregion
}
