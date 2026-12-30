namespace CrestCore.Contracts;

/// An ordered set of colors, equal to another that holds the same colors.
public sealed record ColorPalette(IReadOnlyList<BrandColor> Colors) {
    #region Static Variables

    /// The window's own background under each appearance, as a gray level: about the system's window
    /// color, dark and light.
    private const double DarkWindowLevel = 0.12;
    private const double LightWindowLevel = 0.93;

    /// How strongly a readability fade lies over the sidebar's colors for each unit of fade, and at
    /// most.
    private const double FadeOverlayShare = 0.55;
    private const double MostFadeOverlay = 0.7;

    /// The least WCAG contrast a symbol keeps over what it lies on to be told from it.
    private const double SymbolContrast = 3;

    /// The inks a symbol that can't be told from what it lies on takes instead: a light one, and the dark ones in
    /// the order they are tried.
    private static readonly BrandColor LightInk = DesignBrandPalette.Paper.Brand;
    private static readonly IReadOnlyList<BrandColor> DarkInks = [DesignBrandPalette.Slate.Brand, DesignBrandPalette.Ink.Brand];

    #endregion

    #region Variables

    /// The palette owns its colors, including when a copy replaces them.
    public IReadOnlyList<BrandColor> Colors {
        get;
        init => field = [.. value];
    } = [.. Colors];

    #endregion

    #region Actions - Equality

    public bool Equals(ColorPalette? other) => other is not null && Colors.SequenceEqual(other.Colors);

    public override int GetHashCode() => Colors.Aggregate(Colors.Count, HashCode.Combine);

    #endregion

    #region Actions - Text Tone

    /// The tone that reads best over this palette drawn at <paramref name="strength"/> over a
    /// window whose own text reads <paramref name="window"/>, under a readability fade of
    /// <paramref name="readabilityFade"/>. Each color is measured with APCA, the perceptual contrast
    /// method WCAG 3 takes up, as the sidebar draws it beneath the fade, which darkens the colors under
    /// light text and lightens them under dark text; the tone whose weakest contrast across the palette
    /// is the strongest wins, light on a tie.
    internal SpaceTextTone TextTone(double strength, double readabilityFade, SpaceTextTone window) {
        ArgumentNullException.ThrowIfNull(window);
        double ground = WindowLevel(window);
        double overlay = FadeOverlay(readabilityFade);
        return WeakestContrast(SpaceTextTone.Light, ground, strength, overlay)
            >= WeakestContrast(SpaceTextTone.Dark, ground, strength, overlay) ? SpaceTextTone.Light : SpaceTextTone.Dark;
    }

    /// Whether a symbol in `fill` can be told from every color of this palette, each drawn as
    /// <see cref="TextTone"/> measures it, under the fade `text` takes. The weakest of the fill's colors decides.
    internal bool Shows(ColorFill fill, SpaceTextTone text, double strength, double readabilityFade, SpaceTextTone window) {
        ArgumentNullException.ThrowIfNull(fill);
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(window);
        double overlay = FadeOverlay(readabilityFade);
        return Colors.Select(color => Drawn(color, text, WindowLevel(window), strength, overlay).WcagLuminance).All(ground =>
            fill.Colors.All(color => BrandColor.Contrast(color.WcagLuminance, ground) >= SymbolContrast));
    }

    /// The color a symbol in `colors` takes over this palette, or null where each of its own can be told from
    /// every color it lies on: the first ink that can be, beginning with those of the tone of `text`, or the ink
    /// that stands farthest from the palette where none can.
    internal BrandColor? Ink(IReadOnlyList<BrandColor> colors, SpaceTextTone text) {
        ArgumentNullException.ThrowIfNull(colors);
        ArgumentNullException.ThrowIfNull(text);
        if (Colors.Count == 0) return null;
        double[] grounds = [.. Colors.Select(color => color.WcagLuminance)];
        double Weakest(BrandColor color) => grounds.Min(ground =>
            BrandColor.Contrast((color.WcagLuminance * color.Alpha) + (ground * (1 - color.Alpha)), ground));
        if (colors.All(color => Weakest(color) >= SymbolContrast)) return null;
        IReadOnlyList<BrandColor> inks = text.ReadsLight ? [LightInk, .. DarkInks] : [.. DarkInks, LightInk];
        return inks.FirstOrDefault(ink => Weakest(ink) >= SymbolContrast) ?? inks.MaxBy(Weakest);
    }

    /// The gray level of a window whose own text reads `window`.
    private static double WindowLevel(SpaceTextTone window) => window.ReadsLight ? DarkWindowLevel : LightWindowLevel;

    /// How strongly a readability fade of `readabilityFade` lies over the sidebar's colors, with `bonus`
    /// more where the device asks for it.
    internal static double FadeOverlay(double readabilityFade, double bonus = 0) =>
        Math.Min((readabilityFade * FadeOverlayShare) + bonus, MostFadeOverlay);

    /// The weakest APCA contrast `text` has over any of the colors, each drawn at `strength` over a
    /// window of `ground` gray and faded by `overlay` toward the text's own fade level, or 0 for no
    /// colors.
    private double WeakestContrast(SpaceTextTone text, double ground, double strength, double overlay) {
        double textLuminance = ScreenLuminance(text.TextLevel, text.TextLevel, text.TextLevel);
        return Colors.Count == 0 ? 0 : Colors.Min(color => {
            var drawn = Drawn(color, text, ground, strength, overlay);
            return LightnessContrast(textLuminance, ScreenLuminance(drawn.Red, drawn.Green, drawn.Blue));
        });
    }

    /// `color` as the sidebar shows it: drawn at `strength` over a window of `ground` gray and faded by
    /// `overlay` toward the fade level of `text`.
    private static BrandColor Drawn(BrandColor color, SpaceTextTone text, double ground, double strength, double overlay) {
        double Rendered(double channel) => (channel * strength + ground * (1 - strength)) * (1 - overlay) + text.FadeLevel * overlay;
        return new(Rendered(color.Red), Rendered(color.Green), Rendered(color.Blue));
    }

    /// APCA's screen luminance of a color, with its soft clamp near black.
    private static double ScreenLuminance(double red, double green, double blue) {
        double luminance = 0.2126729 * Math.Pow(red, 2.4) + 0.7151522 * Math.Pow(green, 2.4) + 0.0721750 * Math.Pow(blue, 2.4);
        return luminance < 0.022 ? luminance + Math.Pow(0.022 - luminance, 1.414) : luminance;
    }

    /// APCA's lightness contrast of text of luminance `text` over a background of `background`, as a
    /// magnitude from 0 for none to about 106, whichever way round the two are.
    private static double LightnessContrast(double text, double background) {
        if (Math.Abs(background - text) < 0.0005) return 0;
        if (background > text) {
            double darkOnLight = (Math.Pow(background, 0.56) - Math.Pow(text, 0.57)) * 1.14;
            return darkOnLight < 0.1 ? 0 : (darkOnLight - 0.027) * 100;
        }
        double lightOnDark = (Math.Pow(background, 0.65) - Math.Pow(text, 0.62)) * 1.14;
        return lightOnDark > -0.1 ? 0 : -(lightOnDark + 0.027) * 100;
    }

    #endregion
}
