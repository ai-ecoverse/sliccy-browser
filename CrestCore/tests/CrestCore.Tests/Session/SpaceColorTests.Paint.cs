using System.Reflection;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Native;

using Xunit;

namespace CrestCore.Tests.Session;

/// A Space's look as every window draws it: the colors its sidebar paints and the text over them, how strongly
/// its banner draws, the paint published with its settings, and that paint in a window that dims Space colors.
public sealed partial class SpaceColorTests {
    #region Actions - Tests

    /// A solid sidebar paints its Background alone, whose text reads light here. Every pattern, and a sidebar
    /// drawn as one gradient, paints the two pale colors as well, which only dark text reads over.
    [Fact]
    public void ASidebarsPatternDecidesTheColorsItsTextLiesOver() {
        BrandColor violet = new(0.4, 0.3, 0.7), cream = new(1, 0.95, 0.8), mint = new(0.8, 1, 0.9);
        var solid = SpaceBranding.Neutral with {
            Colors = new([violet, cream, mint]),
            ColorGradients = null,
            ThemeMode = SpaceThemeMode.Banner,
            BannerPattern = SpaceBannerPattern.Solid,
            BannerStrength = 1,
            ReadabilityFade = 0,
            TextColorMode = SpaceTextColorMode.Automatic
        };

        AssertPaint(solid, [violet], SpaceTextTone.Light);
        Assert.All(SpaceBannerPattern.All.Where(pattern => pattern != SpaceBannerPattern.Solid),
            pattern => AssertPaint(solid with { BannerPattern = pattern }, [violet, cream, mint], SpaceTextTone.Dark));
        AssertPaint(solid with { ThemeMode = SpaceThemeMode.Gradient }, [violet, cream, mint], SpaceTextTone.Dark);
    }

    /// How strongly a faint and a strong look's banner draws under each accessibility setting: reduced
    /// transparency keeps a faint one nearly solid under more of a veil, increased contrast adds to the
    /// veil, and no veil passes the most there is.
    [Fact]
    public void ABannersOpacityFollowsTheAccessibilitySettings() {
        var faint = SpaceBranding.Neutral with { BannerStrength = 0.4, ReadabilityFade = 0.2 };
        var strong = SpaceBranding.Neutral with { BannerStrength = 0.95, ReadabilityFade = 1 };

        AssertBanner(faint, (BannerSetting.Standard, 0.4, 0.11), (BannerSetting.ReducedTransparency, 0.85, 0.231),
            (BannerSetting.IncreasedContrast, 0.4, 0.21), (BannerSetting.Both, 0.85, 0.331));
        AssertBanner(strong, (BannerSetting.Standard, 0.95, 0.55), (BannerSetting.ReducedTransparency, 0.95, 0.55),
            (BannerSetting.IncreasedContrast, 0.95, 0.65), (BannerSetting.Both, 0.95, 0.65));
        Assert.Equal(0.7, BannerSetting.IncreasedContrast.Over(strong with { ReadabilityFade = 1.2 }).Veil, Tolerance);
    }

    /// A Space whose look is set through the intent publishes, with its settings, the paint the look it
    /// keeps works out, on the wire every platform reads.
    [Fact]
    public void ASpacePublishesThePaintOfTheLookItKeeps() {
        using var app = new CrestApp();
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, null)));
        var space = app.Workspace(workspace).Current.Spaces[0].Id;
        var look = SpaceHouse.Dragon.Look with { ReadabilityFade = 3 };

        var published = Assert.Single(app.Send(new SetSpaceBranding(workspace, space, look)).OfType<SpaceSettingsChanged>());

        byte[] expected = Encoded(writer => ContractCodec.WriteSpacePaint(writer, SpaceBranding.Normalized(look).Paint()));
        Assert.Equal(expected, Encoded(writer => ContractCodec.WriteSpacePaint(writer, published.Settings.Paint)));
        Assert.True(Encoded(writer => ContractCodec.WriteChange(writer, published)).AsSpan().IndexOf(expected) >= 0,
            "The change the core publishes carries the paint.");
    }

    /// Moving the device's dark dimming publishes a change the dimmed-Spaces question declares, so a
    /// platform holding its answer asks again, and the answer it then gets is dimmed.
    [Fact]
    public void DimmedSpacesRefreshWhenTheDimmingMoves() {
        using var app = new CrestApp();
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, null)));
        var before = app.Query(new DimmedSpaces(workspace)).Spaces[0];
        Assert.Equal(app.Workspace(workspace).Current.Spaces[0].Settings.Paint.Primary, before.Shown.Paint.Primary);

        var changes = app.Send(new SetAppearanceNumber(AppearanceNumber.DarkSpaceDimming, 0.6));

        Assert.Contains(Assert.Single(changes.OfType<DeviceAppearanceChanged>()).GetType(), DeclaredRefreshes());
        var after = app.Query(new DimmedSpaces(workspace)).Spaces[0];
        Assert.Equal(before.SpaceId, after.SpaceId);
        var look = app.Workspace(workspace).Current.Spaces[0].Settings.Look;
        Assert.Equal(look.Appearing(0.6).PrimaryColor, after.Shown.Paint.Primary);
        Assert.NotEqual(before.Shown.Paint.Primary, after.Shown.Paint.Primary);
        Assert.Equal(look.ReadabilityFade * 0.4, after.Shown.Look.ReadabilityFade, Tolerance);
    }

    /// Changing a Space's look publishes a change the dimmed-Spaces question declares, and the answer
    /// it then gets is the new look's, dimmed.
    [Fact]
    public void DimmedSpacesRefreshWhenALookChanges() {
        using var app = new CrestApp();
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, null)));
        app.Send(new SetAppearanceNumber(AppearanceNumber.DarkSpaceDimming, 0.35));
        var space = app.Workspace(workspace).Current.Spaces[0].Id;
        var before = app.Query(new DimmedSpaces(workspace)).Spaces.Single(dimmedSpace => dimmedSpace.SpaceId == space);
        var look = SpaceHouse.Dragon.Look;

        var changes = app.Send(new SetSpaceBranding(workspace, space, look));

        Assert.Contains(Assert.Single(changes.OfType<SpaceSettingsChanged>()).GetType(), DeclaredRefreshes());
        var after = app.Query(new DimmedSpaces(workspace)).Spaces.Single(dimmedSpace => dimmedSpace.SpaceId == space);
        Assert.Equal(SpaceBranding.Normalized(look).Appearing(0.35).PrimaryColor, after.Shown.Paint.Primary);
        Assert.NotEqual(before.Shown.Paint.Primary, after.Shown.Paint.Primary);
    }

    #endregion

    #region Actions - Comparing

    /// Asserts that `look`'s sidebar paints exactly `painted` and its text reads `tone` over any window.
    private static void AssertPaint(SpaceBranding look, IReadOnlyList<BrandColor> painted, SpaceTextTone tone) {
        var paint = look.Paint();
        Assert.Equal(painted, paint.SidebarColors);
        Assert.Same(tone, paint.ToneInLightWindow);
        Assert.Same(tone, paint.ToneInDarkWindow);
    }

    /// Asserts that `look`'s paint carries exactly these banner opacities, in this order.
    private static void AssertBanner(SpaceBranding look, params (BannerSetting Setting, double Field, double Veil)[] expected) {
        var banner = look.Paint().Banner;
        Assert.Equal(expected.Select(opacity => opacity.Setting), banner.Select(opacity => opacity.Setting));
        foreach (var (opacity, (_, field, veil)) in banner.Zip(expected)) {
            Assert.Equal(field, opacity.Field, Tolerance);
            Assert.Equal(veil, opacity.Veil, Tolerance);
        }
    }

    private static byte[] EncodedPaint(SpacePaint paint) => Encoded(writer => ContractCodec.WriteSpacePaint(writer, paint));

    private static byte[] Encoded(Action<WireWriter> write) {
        var writer = new WireWriter();
        write(writer);
        return writer.WrittenSpan.ToArray();
    }

    /// The changes the dimmed-Spaces question declares refresh it.
    private static IReadOnlyList<Type> DeclaredRefreshes() => typeof(DimmedSpaces).GetCustomAttribute<RefreshedByAttribute>()!.Changes;

    #endregion
}
