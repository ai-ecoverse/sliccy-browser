namespace CrestCore.Contracts;

/// Scheme-aware semantic roles over `DesignBrandPalette`. Cream and paper
/// become cinder and charcoal in dark appearance, and Crest blue is lifted so
/// it stays readable without reading as another color. `All` is append-only.
public sealed class DesignBrandTheme {
    #region Static Variables

    /// Anything a person can press or select, as a fill, stroke or glyph.
    public static readonly DesignBrandTheme Accent = new(
        name: "accent",
        light: DesignBrandPalette.CrestBlue.Color,
        dark: new(Red: 79, Green: 142, Blue: 224));

    /// The accent when it is text, clearing 4.5:1 on canvas, surface and a selected row's wash. In light that takes
    /// Crest blue a shade deeper, and in dark it is lifted further than the tint.
    public static readonly DesignBrandTheme AccentText = new(
        name: "accentText",
        light: new(Red: 34, Green: 92, Blue: 172),
        dark: new(Red: 122, Green: 170, Blue: 235));

    /// The fill of the primary action that leads on, under white text: Crest blue in both schemes, since the lifted
    /// accent would leave white text short of 4.5:1.
    public static readonly DesignBrandTheme Action = new(
        name: "action",
        light: DesignBrandPalette.CrestBlue.Color,
        dark: DesignBrandPalette.CrestBlue.Color);

    /// The page ground content sits on: cream in light, cinder in dark.
    public static readonly DesignBrandTheme Canvas = new(
        name: "canvas",
        light: DesignBrandPalette.Cream.Color,
        dark: DesignBrandPalette.Cinder.Color);

    /// A raised card or panel on the canvas: paper in light, charcoal in dark.
    public static readonly DesignBrandTheme Surface = new(
        name: "surface",
        light: DesignBrandPalette.Paper.Color,
        dark: DesignBrandPalette.Charcoal.Color);

    /// Small caps labels: gold on cream, butter on dark grounds.
    public static readonly DesignBrandTheme Label = new(
        name: "label",
        light: DesignBrandPalette.Gold.Color,
        dark: DesignBrandPalette.Butter.Color);

    /// The opaque surface of a popover or floating flyout.
    public static readonly DesignBrandTheme Flyout = new("flyout", Surface.Light, Surface.Dark);

    /// Display and body ink on the brand's canvas and raised surfaces.
    public static readonly DesignBrandTheme TextDisplay = new(
        "textDisplay", DesignBrandPalette.Ink.Color, DesignBrandPalette.Paper.Color);

    /// Subordinate ink on canvas, surface and flyout.
    public static readonly DesignBrandTheme TextSecondary = new(
        "textSecondary", new(Red: 94, Green: 92, Blue: 88), new(Red: 186, Green: 181, Blue: 175));

    /// The warm hairline on light paper, and paper at a fifth over dark grounds, where it loses definition sooner.
    public static readonly DesignBrandTheme Line = new(
        "line", DesignBrandPalette.Hairline.Color, DesignBrandPalette.Paper.Color, darkAlpha: 0.22);

    /// The scheme-independent light quiet zone and dark modules of a scannable code.
    public static readonly DesignBrandTheme QrSurface = new("qrSurface", new(255, 255, 255), new(255, 255, 255));
    public static readonly DesignBrandTheme QrInk = new("qrInk", new(0, 0, 0), new(0, 0, 0));

    /// Every brand theme role, in wire tag order.
    public static IReadOnlyList<DesignBrandTheme> All { get; } = [
        Accent, AccentText, Action, Canvas, Surface, Label, Flyout, TextDisplay, TextSecondary, Line, QrSurface, QrInk
    ];

    #endregion

    #region Variables

    /// The token's stable name.
    public string Name { get; }

    /// The role's color in light appearance.
    public DesignRgb Light { get; }

    /// The role's color in dark appearance.
    public DesignRgb Dark { get; }

    public double LightAlpha { get; }
    public double DarkAlpha { get; }

    #endregion

    #region Constructors

    private DesignBrandTheme(string name, DesignRgb light, DesignRgb dark, double lightAlpha = 1, double darkAlpha = 1) {
        Name = name;
        Light = light;
        Dark = dark;
        LightAlpha = lightAlpha;
        DarkAlpha = darkAlpha;
    }

    #endregion

    #region Actions - Lookup

    /// The brand theme role named `name`, or null if none matches.
    public static DesignBrandTheme? Named(string? name) => All.FirstOrDefault(role => role.Name == name);

    #endregion
}
