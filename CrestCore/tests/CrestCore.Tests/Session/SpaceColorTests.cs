using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Native;

using Xunit;

namespace CrestCore.Tests.Session;

/// The core alone decides the colors every device draws a Space, a folder and a tab in, so these hold a few
/// plain colors to answers a person can work out: which tone reads over a color, what the harmony may add
/// beside it, where it lies on the wheel, and what an icon is seen in.
public sealed partial class SpaceColorTests {
    #region Static Variables

    private const double Tolerance = 1e-9;

    #endregion

    #region Actions - Tests

    /// Text is light over black and dark over white, and turns between these two grays.
    [Theory]
    [InlineData(0, true)]
    [InlineData(0.6, true)]
    [InlineData(0.7, false)]
    [InlineData(1, false)]
    public void TextTurnsDarkOnceAColorIsLightEnough(double level, bool readsLight) =>
        Assert.Equal(readsLight, new BrandColor(level, level, level).TextTone.ReadsLight);

    /// Text that reads over a color reads over the two Crest adds beside it, at 4.5:1 or as well as over the
    /// color itself where that is less.
    [Fact]
    public void TheColorsCrestAddsKeepTheTextReadable() {
        foreach (var tincture in Tincture.All) {
            double luminance = tincture.Color.WcagLuminance;
            double text = BrandColor.Contrast(1, luminance) >= BrandColor.Contrast(0, luminance) ? 1 : 0;
            double floor = Math.Min(4.5, BrandColor.Contrast(text, luminance));
            Assert.All(ColorHarmony.Run(tincture.Color),
                added => Assert.True(BrandColor.Contrast(text, added.WcagLuminance) >= floor - 1e-6, $"{tincture.Name} takes {added}"));
        }
    }

    /// Each color's turn from red, its distance from the gray center and its lightness, and the color those
    /// make again.
    [Theory]
    [InlineData(1, 0, 0, 0, 1, 0.5)]
    [InlineData(1, 1, 0, 1 / 6.0, 1, 0.5)]
    [InlineData(0, 0, 1, 4 / 6.0, 1, 0.5)]
    [InlineData(0.25, 0.75, 0.75, 0.5, 0.5, 0.5)]
    [InlineData(0.5, 0.5, 0.5, 0, 0, 0.5)]
    [InlineData(1, 1, 1, 0, 0, 1)]
    public void TheWheelPlacesPlainColors(double red, double green, double blue, double hue, double vibrancy, double lightness) {
        BrandColor color = new(red, green, blue);
        ColorWheelPoint point = new(color);

        Assert.Equal(hue, point.Hue, Tolerance);
        Assert.Equal(vibrancy, point.Vibrancy, Tolerance);
        Assert.Equal(lightness, point.Lightness, Tolerance);
        AssertColor(color, point.Color);
    }

    /// An orange square on white is seen in both and ringed in orange, unless its page declares a vivid color.
    /// An icon with nothing drawn has no colors, and rings only in such a color.
    [Fact]
    public void AnIconIsSeenInItsOwnColors() {
        const int Side = 16;
        byte[] square = [.. Enumerable.Range(0, Side * Side).SelectMany(pixel =>
            pixel % Side is >= 4 and < 12 && pixel / Side is >= 4 and < 12 ? new byte[] { 230, 90, 20, 255 } : [255, 255, 255, 255])];
        StandaloneAnswers answers = new();
        TabIconAccent green = new(0.1, 0.6, 0.3), gray = new(0.5, 0.5, 0.5);

        var seen = answers.Query(new FaviconColors(square, Side, Side, SiteTheme: null));
        Assert.Equal((230, 90, 20), Bytes(seen.Ring));
        Assert.Equal([(255, 255, 255), (230, 90, 20)], seen.Prominent.Select(Bytes));
        Assert.Equal(green, answers.Query(new FaviconColors(square, Side, Side, green)).Ring);
        Assert.Equal((230, 90, 20), Bytes(answers.Query(new FaviconColors(square, Side, Side, gray)).Ring));

        FaviconColors empty = new(new byte[Side * Side * 4], Side, Side, SiteTheme: null);
        Assert.Null(answers.Query(empty).Ring);
        Assert.Empty(answers.Query(empty).Prominent);
        Assert.Equal(green, answers.Query(empty with { SiteTheme = green }).Ring);
        Assert.Null(answers.Query(empty with { SiteTheme = gray }).Ring);
    }

    /// A folder's text keeps the tone its Space chose, a window that dims Space colors works it out from the
    /// colors whatever was chosen, and so does a Space that chose none.
    [Fact]
    public void AFoldersTextFollowsItsSurfaceUnlessTheSpaceKeepsATone() {
        StandaloneAnswers answers = new();
        FolderSurface navy = new(new(0.05, 0.1, 0.3), Behind: null, Intensity: 1, SpaceTextColorMode.Dark, DimsSpaceColors: false,
            Content: SpaceTextTone.Dark, Material: SpaceTextTone.Dark, ReducesTransparency: false, ShowsFill: true);
        Assert.Same(SpaceTextTone.Dark, answers.Query(navy).Text);
        Assert.Same(SpaceTextTone.Light, answers.Query(navy with { DimsSpaceColors = true }).Text);
        Assert.Same(SpaceTextTone.Light, answers.Query(navy with { TextMode = SpaceTextColorMode.Automatic }).Text);
    }

    /// A custom app icon keeps its colors as picked, a light banner clear of the cream tile and a dark one
    /// clear of the near-black tile.
    [Fact]
    public void ACustomAppIconsBannersStayClearOfBothTiles() {
        StandaloneAnswers answers = new();
        BrandColor[] picked = [new(1, 1, 1), new(0, 0, 0), new(0.98, 0.95, 0.4)];
        var icon = answers.Query(new CustomAppIcon(picked));
        Assert.Equal(picked, icon.Picked);
        Assert.All(icon.Light, banner => Assert.InRange(banner.Perceived.Lightness, 0, 0.8501));
        Assert.All(icon.Dark, banner => Assert.InRange(banner.Perceived.Lightness, 0.4799, 1));
    }

    #endregion

    #region Actions - Comparing

    private static void AssertColor(BrandColor expected, BrandColor actual) {
        Assert.Equal(expected.Red, actual.Red, Tolerance);
        Assert.Equal(expected.Green, actual.Green, Tolerance);
        Assert.Equal(expected.Blue, actual.Blue, Tolerance);
    }

    /// An icon color as the pixels it came from spelled it.
    private static (int Red, int Green, int Blue) Bytes(TabIconAccent? color) {
        Assert.NotNull(color);
        return ((int)Math.Round(color.Red * 255), (int)Math.Round(color.Green * 255), (int)Math.Round(color.Blue * 255));
    }

    #endregion
}
