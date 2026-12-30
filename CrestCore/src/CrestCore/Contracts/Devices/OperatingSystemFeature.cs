namespace CrestCore.Contracts;

/// Something only some systems or devices of a platform have, which the
/// platform finds out at run time and names when it asks the core what to
/// offer. A feature travels as its index in `All`, so `All` is append-only.
public sealed class OperatingSystemFeature {
    #region Static Variables

    /// The system translates a page without showing its own interface, so a
    /// page can translate without the person asking: macOS 26, and every
    /// iPhone and iPad release Crest runs on.
    public static readonly OperatingSystemFeature AutomaticTranslation = new(name: "automaticTranslation");

    /// WebKit exposes the 60 frames a second page-rendering preference on this
    /// operating system, so Feature Flags can offer Allow 120 FPS.
    public static readonly OperatingSystemFeature HighFrameRateFeatureFlag = new(name: "highFrameRateFeatureFlag");

    /// The device folds, and has an outer display it shows Crest on while it is
    /// closed. The system says so once a window is on one of its displays.
    public static readonly OperatingSystemFeature FoldingDisplay = new(name: "foldingDisplay");

    public static IReadOnlyList<OperatingSystemFeature> All { get; } = [AutomaticTranslation, HighFrameRateFeatureFlag, FoldingDisplay];

    #endregion

    #region Variables

    public string Name { get; }

    #endregion

    #region Constructors

    private OperatingSystemFeature(string name) {
        Name = name;
    }

    #endregion

    #region Actions - Lookup

    public static OperatingSystemFeature? Named(string? name) => All.FirstOrDefault(feature => feature.Name == name);

    #endregion
}
