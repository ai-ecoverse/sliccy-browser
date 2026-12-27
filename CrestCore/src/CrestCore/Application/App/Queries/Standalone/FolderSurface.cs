using CrestCore.Application;

namespace CrestCore.Contracts;

/// The surface a folder, group or split wears in `Color`: how strongly its tint draws, the color that
/// makes over what lies under it, and the tone its text reads in. `Behind` is the color of the folder
/// around it, or null where it lies on the material itself, whose own text reads `Material`. `Content` is
/// the tone text reads in without the folder, `TextMode` the Space's choice of text color, which a window
/// that dims Space colors, `DimsSpaceColors`, works out from the colors instead. `Intensity` is the look's
/// folder color strength, from 0 to 1. It reads no state, so a host may ask it without an app.
public sealed record FolderSurface(BrandColor Color, BrandColor? Behind, double Intensity, SpaceTextColorMode TextMode,
    bool DimsSpaceColors, SpaceTextTone Content, SpaceTextTone Material, bool ReducesTransparency, bool ShowsFill)
    : StandaloneQuery<FolderSurfacePaint> {
    #region Static Variables

    /// How strongly the faintest tint draws where the device reduces transparency.
    private const double OpaqueWash = 0.28;

    #endregion

    #region Variables

    /// How strongly the tint draws: a wash at least, and solid at full intensity.
    private double FillOpacity {
        get {
            double strength = double.IsFinite(Intensity) ? Math.Clamp(Intensity, 0, 1) : 0;
            double baseline = ReducesTransparency ? OpaqueWash : DesignOpacity.FolderWash.Alpha;
            return baseline + (1 - baseline) * strength;
        }
    }

    /// What the tint lies over: the folder around this one, or the material, black under light text and white
    /// under dark.
    private BrandColor Ground => Behind ?? new(Material.FadeLevel, Material.FadeLevel, Material.FadeLevel);

    /// The tone the Space keeps its text in, or null where the colors decide.
    private SpaceTextTone? KeptText => (DimsSpaceColors ? SpaceTextColorMode.Automatic : TextMode).Forced(Content);

    #endregion

    #region Actions - Answering

    internal override FolderSurfacePaint Answer(StandaloneContext context) {
        if (!ShowsFill) return new(FillOpacity, Behind, KeptText ?? Content);
        var composite = Color.Over(Ground, FillOpacity);
        return new(FillOpacity, composite, KeptText ?? (Intensity > 0 ? composite.TextTone : Content));
    }

    #endregion
}
