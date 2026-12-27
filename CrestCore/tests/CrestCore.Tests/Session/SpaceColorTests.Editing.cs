using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

namespace CrestCore.Tests.Session;

/// Editing a Space's look: what each edit changes, what the galleries offer and show, what a shuffle may
/// make, and which Spaces refuse an edit.
public sealed partial class SpaceColorTests {
    #region Actions - Tests

    /// Every `SpaceLookEdit` applied through `EditSpaceLook` produces the same normalized look as
    /// `EditedLook` and publishes `SpaceSettingsChanged` with that look and its paint.
    [Fact]
    public void EditSpaceLookAppliesEveryEditAndPublishesPaint() {
        using var app = new CrestApp();
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, null)));
        var space = app.Workspace(workspace).Current.Spaces[0].Id;
        app.Send(new SetSpaceBranding(workspace, space, SpaceHouse.Lion.Look));
        StandaloneAnswers answers = new();

        SpaceLookEdit[] edits = [
            new WellFillEdit(SpaceWell.Background, new([new(0.15, 0.3, 0.6), new(0.25, 0.5, 0.7)], SpaceGradientKind.Linear, 45)),
            new CrestLayerFillEdit(CrestLayer.Field, new([new(0.85, 0.4, 0.2)], SpaceGradientKind.Linear, 90)),
            new FollowSpaceColorsEdit(),
            new BannerPatternEdit(SpaceBannerPattern.Chevron),
            new CrestFinishEdit(CrestFinishChoice.Embossed),
            new PaletteEdit(SpacePalette.Sunset),
            new ShuffleEdit(Seed: 42),
            new LookNumberEdit(LookNumber.Texture, 0.6),
            new TextColorEdit(SpaceTextColorMode.Dark),
            new HouseCrestEdit(SpaceHouse.Moon),
            new CrestPartEdit(new CrestBorderOption(CrestTrim.Laurel)),
            new CrestChargeEdit(new CrestCharge(CrestChargeKind.Monogram, Text: "cr", Style: CrestMonogramStyle.Sans)),
            new IconStyleEdit(SpaceIconStyle.SimpleSymbol),
            new HouseEdit(SpaceHouse.Storm)
        ];

        foreach (var edit in edits) {
            var before = app.Workspace(workspace).Current.Spaces[0].Settings.Look;
            var expected = answers.Query(new EditedLook(before, edit));
            var published = Assert.Single(app.Send(new EditSpaceLook(workspace, space, edit)).OfType<SpaceSettingsChanged>());
            Assert.Equal(expected, published.Settings.Branding);
            Assert.Equal(EncodedPaint(expected.Paint()), EncodedPaint(published.Settings.Paint));
        }
    }

    /// Moving one of a look's numbers sets that one, held between 0 and 1, and leaves the others.
    [Fact]
    public void LookNumbersMoveOnlyThemselves() {
        StandaloneAnswers answers = new();
        var look = SpaceHouse.Dragon.Look;
        foreach (var number in LookNumber.All) {
            var moved = answers.Query(new EditedLook(look, new LookNumberEdit(number, 0.25)));
            foreach (var each in LookNumber.All) Assert.Equal(each == number ? 0.25 : each.Value(look), each.Value(moved));
            Assert.True(moved.HasCustomAppearance);
            Assert.Equal(1, number.Value(answers.Query(new EditedLook(look, new LookNumberEdit(number, 3)))));
        }
    }

    /// Going back to heraldry from a letter brings back the crest's own figure, and picking a figure replaces it.
    [Fact]
    public void CrestsKeepTheirFigureUnderACustomCharge() {
        StandaloneAnswers answers = new();
        var lettered = answers.Query(new EditedLook(SpaceHouse.Lion.Look,
            new CrestChargeEdit(new CrestCharge(CrestChargeKind.Monogram, Text: "c", Style: CrestMonogramStyle.Serif))));
        Assert.Equal(CrestChargeKind.Monogram, lettered.Crest.ResolvedCharge.Kind);
        Assert.Equal(new CrestCharge(CrestChargeKind.Heraldic, CrestSymbol.Lion),
            answers.Query(new EditedLook(lettered, new CrestChargeEdit(Charge: null))).Crest.ResolvedCharge);
        Assert.Equal(new CrestCharge(CrestChargeKind.Heraldic, CrestSymbol.Stag),
            answers.Query(new EditedLook(lettered, new CrestChargeEdit(Charge: null, CrestSymbol.Stag))).Crest.ResolvedCharge);
    }

    /// Making any gallery tile's edit gives the look the tile shows, and that tile alone is then worn.
    [Fact]
    public void GalleryTilesShowTheLookTheirEditMakes() {
        StandaloneAnswers answers = new();
        var look = SpaceHouse.Dragon.Look;
        Assert.Empty(answers.Query(new LookChoices(look)).Galleries);
        foreach (var step in CrestStudioStep.All) {
            var galleries = answers.Query(new LookChoices(look, step)).Galleries;
            Assert.Equal(step.Parts, galleries.Select(gallery => gallery.Part));
            foreach (var gallery in galleries) {
                foreach (var tile in gallery.Tiles) {
                    var worn = answers.Query(new EditedLook(look, tile.Edit));
                    Assert.Equal(tile.Preview.Look, worn);
                    Assert.Equal(EncodedPaint(worn.Paint()), EncodedPaint(tile.Preview.Paint));
                }
                foreach (var tile in new[] { gallery.Tiles[0], gallery.Tiles[^1] }) {
                    var chosen = answers.Query(new LookChoices(tile.Preview.Look, step)).Galleries.Single(each => each.Part == gallery.Part);
                    Assert.Equal(tile.Title, Assert.Single(chosen.Tiles, each => each.IsWorn).Title);
                }
            }
        }
    }

    /// `EditSpaceLook` refuses a borrowed workspace and a locked Space, matching `SetSpaceBranding`.
    [Fact]
    public void EditSpaceLookRefusesUnownedOrLockedSpace() {
        using var app = new CrestApp();
        var seed = new StandaloneAnswers().Query(new FirstInstallSession());
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Persistent, seed)));
        var space = app.Workspace(workspace).Current.Spaces[0];
        var borrowed = TestWorkspaces.Opened(app.Send(new BorrowSpace(workspace, space.Id, space.ProfileId)));

        Assert.Equal(new BorrowedProfileRequiresOwner(borrowed), Assert.Throws<Rejected>(() =>
            app.Send(new EditSpaceLook(borrowed, space.Id, new PaletteEdit(SpacePalette.Ocean)))).Rejection);

        app.Send(new SetSpaceAccess(workspace, space.Id, SpaceAccessPolicy.DeviceOwnerAuthentication));
        app.Send(new LockSpace(space.Id));

        Assert.Equal(new SpaceLocked(space.Id), Assert.Throws<Rejected>(() =>
            app.Send(new EditSpaceLook(workspace, space.Id, new PaletteEdit(SpacePalette.Ocean)))).Rejection);
    }

    /// Shuffling with several seeds in every house always yields offered parts, in-bounds layer
    /// indices, a self-normalized branding, and deterministic output for each seed.
    [Fact]
    public void ShuffleProducesValidNormalizedCrestsAcrossSeedsAndHouses() {
        StandaloneAnswers answers = new();
        foreach (var house in SpaceHouse.All) {
            for (int seed = 0; seed < 20; seed++) {
                var edit = new ShuffleEdit(seed);
                var shuffled = answers.Query(new EditedLook(house.Look, edit));
                Assert.Equal(SpaceIconStyle.LayeredCrest, shuffled.IconStyle);
                Assert.Contains(shuffled.Crest.Backplate, CrestBackplate.Offered);
                Assert.Contains(shuffled.Crest.FieldDivision, CrestFieldDivision.Offered);
                Assert.Contains(shuffled.Crest.Ordinary, CrestOrdinary.Offered);
                Assert.True(shuffled.Crest.Symbol.IsOffered);
                Assert.Contains(shuffled.Crest.Trim, CrestTrim.Offered);
                Assert.Contains(shuffled.Crest.ChargeLayout, CrestChargeLayout.Offered);
                Assert.Null(shuffled.Crest.Charge);
                Assert.True(shuffled.CrestFollowsSpace);
                Assert.True(shuffled.HasCustomAppearance);
                int count = shuffled.Crest.LayerColorCount(shuffled.Colors);
                foreach (var layer in CrestLayer.All) {
                    int index = layer.ColorIndex(shuffled.Crest);
                    Assert.InRange(index, 0, count - 1);
                }
                Assert.Equal(shuffled, SpaceBranding.Normalized(shuffled));
            }
            Assert.Equal(answers.Query(new EditedLook(house.Look, new ShuffleEdit(777))),
                answers.Query(new EditedLook(house.Look, new ShuffleEdit(777))));
        }
    }

    /// Crest Studio's galleries offer their parts in this order, each
    /// followed by a part the crest wears that is none of them, and a sidebar drawn as one gradient wears Solid.
    [Fact]
    public void LookChoicesOfferTheMacsPartsInItsOrder() {
        Assert.Equal(["shield", "frenchShield", "circle", "seal", "hexagon", "octagon", "diamond", "banner"],
            CrestBackplate.Offered.Select(part => part.Name));
        Assert.Equal(["plain", "perPale", "perFess", "perBend", "perChevron", "quarterly", "barry"],
            CrestFieldDivision.Offered.Select(part => part.Name));
        Assert.Equal(["none", "pale", "fess", "bend", "chevron", "cross", "saltire", "chief"],
            CrestOrdinary.Offered.Select(part => part.Name));
        Assert.Equal(["none", "line", "doubleLine", "laurel", "sunburst", "doubleRing", "beaded"],
            CrestTrim.Offered.Select(part => part.Name));
        Assert.Equal(["single", "paired", "trio"], CrestChargeLayout.Offered.Select(part => part.Name));

        StandaloneAnswers answers = new();
        var look = SpaceHouse.Lion.Look;
        var offered = look with {
            Crest = look.Crest with {
                Backplate = CrestBackplate.Seal,
                FieldDivision = CrestFieldDivision.Barry,
                Ordinary = CrestOrdinary.Chief,
                Trim = CrestTrim.Laurel,
                ChargeLayout = CrestChargeLayout.Trio
            }
        };
        Assert.Equal(CrestBackplate.Offered, Gallery(offered, CrestStudioStep.Shape, CrestPart.Shape, crest => crest.Backplate));
        Assert.Equal(CrestFieldDivision.Offered, Gallery(offered, CrestStudioStep.Field, CrestPart.Field, crest => crest.FieldDivision));
        Assert.Equal(CrestOrdinary.Offered, Gallery(offered, CrestStudioStep.Band, CrestPart.Band, crest => crest.Ordinary));
        Assert.Equal(CrestTrim.Offered, Gallery(offered, CrestStudioStep.Border, CrestPart.Border, crest => crest.Trim));
        Assert.Equal(CrestChargeLayout.Offered,
            Gallery(offered, CrestStudioStep.Emblem, CrestPart.Arrangement, crest => crest.ChargeLayout));

        var kept = look with {
            Crest = look.Crest with {
                Backplate = CrestBackplate.RoundedSquare,
                FieldDivision = CrestFieldDivision.Checky,
                Ordinary = CrestOrdinary.Pall,
                Trim = CrestTrim.Seal,
                ChargeLayout = CrestChargeLayout.Ring
            }
        };
        Assert.Equal([.. CrestBackplate.Offered, CrestBackplate.RoundedSquare],
            Gallery(kept, CrestStudioStep.Shape, CrestPart.Shape, crest => crest.Backplate));
        Assert.Equal([.. CrestFieldDivision.Offered, CrestFieldDivision.Checky],
            Gallery(kept, CrestStudioStep.Field, CrestPart.Field, crest => crest.FieldDivision));
        Assert.Equal([.. CrestOrdinary.Offered, CrestOrdinary.Pall],
            Gallery(kept, CrestStudioStep.Band, CrestPart.Band, crest => crest.Ordinary));
        Assert.Equal([.. CrestTrim.Offered, CrestTrim.Seal],
            Gallery(kept, CrestStudioStep.Border, CrestPart.Border, crest => crest.Trim));
        Assert.Equal([.. CrestChargeLayout.Offered, CrestChargeLayout.Ring],
            Gallery(kept, CrestStudioStep.Emblem, CrestPart.Arrangement, crest => crest.ChargeLayout));

        var patterned = look with { ThemeMode = SpaceThemeMode.Banner, BannerPattern = SpaceBannerPattern.Chevron };
        Assert.Equal(SpaceBannerPattern.Chevron, answers.Query(new LookChoices(patterned)).WornPattern);
        Assert.Equal(SpaceBannerPattern.Solid,
            answers.Query(new LookChoices(patterned with { ThemeMode = SpaceThemeMode.Gradient })).WornPattern);

        // The part each tile of `part`'s gallery wears.
        IReadOnlyList<TPart> Gallery<TPart>(SpaceBranding shown, CrestStudioStep step, CrestPart part, Func<SpaceCrest, TPart> worn) =>
            [.. answers.Query(new LookChoices(shown, step)).Galleries.Single(gallery => gallery.Part == part).Tiles
                .Select(tile => worn(tile.Preview.Look.Crest))];
    }

    #endregion
}
