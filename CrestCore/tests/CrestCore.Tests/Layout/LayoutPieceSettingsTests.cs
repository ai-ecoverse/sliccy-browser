using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// What the layout editor offers to set of a piece, by where the piece stands,
/// and what each change of it does.
public sealed class LayoutPieceSettingsTests {
    #region Actions - Reading

    private static DeviceLayout Applied(CrestApp app, LayoutPreset preset) =>
        Layout(app.Send(new ApplyLayoutPreset(preset, Layout(app.Send(new AdoptDeviceLayout())).Revision)));

    private static LayoutPiece Piece(DeviceLayout layout, LayoutPieceKind kind) => layout.Pieces().Single(piece => piece.Kind == kind);

    private static LayoutPieceDescription Described(CrestApp app, DeviceLayout layout, Guid id) =>
        app.Query(new DescribeLayoutPiece(Drawn(layout, 1280), EditFacts, id, Button: null));

    private static T Control<T>(LayoutPieceDescription described, LayoutPieceSetting setting) where T : LayoutPieceControl =>
        Assert.IsType<T>(described.Rows.Single(row => row.Setting == setting).Control);

    private static bool Offers(LayoutPieceDescription described, LayoutPieceSetting setting) => described.Rows.Any(row => row.Setting == setting);

    #endregion

    #region Actions - Testing

    [Fact]
    public void EveryPieceOffersEachSettingOnceAndNoneWhereTheLayoutLacksIt() {
        using var app = new CrestApp();
        foreach (var preset in LayoutPreset.All) {
            var layout = Applied(app, preset);
            foreach (var piece in layout.Pieces()) {
                var settings = Described(app, layout, piece.Id).Rows.Select(row => row.Setting).ToList();
                Assert.Equal(settings.Distinct(), settings);
            }
            var missing = Described(app, layout, Guid.NewGuid());
            Assert.Empty(missing.Rows);
            Assert.Null(missing.PinsHeld);
        }
    }

    [Fact]
    public void TopAddressAlignmentDefaultsToCenteredAndUpdatesTheDevicePreference() {
        using var app = new CrestApp();
        var bar = Applied(app, LayoutPreset.TopBar);
        var field = Piece(bar, LayoutPieceKind.AddressField).Id;
        LayoutPieceOption Option(SettingsLabel label) =>
            Control<LayoutChoiceControl>(Described(app, bar, field), LayoutPieceSetting.AddressAlignment).Options
                .Single(option => option.Title == new SettingsLabelText(label));

        bool AlignsLeftAfterChoosing(SettingsLabel label) =>
            Assert.Single(app.Send(Assert.Single(Option(label).Choose)).OfType<DeviceAppearanceChanged>()).Appearance.Address.AlignsLeft;

        Assert.True(Option(SettingsLabel.Centered).IsSelected);
        Assert.True(AlignsLeftAfterChoosing(SettingsLabel.Left));
        Assert.False(AlignsLeftAfterChoosing(SettingsLabel.Centered));
    }

    [Fact]
    public void AnAddressFieldOffersThePaletteOnlyAlongABar() {
        using var app = new CrestApp();
        var bar = Applied(app, LayoutPreset.TopBar);
        var along = Described(app, bar, Piece(bar, LayoutPieceKind.AddressField).Id);
        Assert.True(Offers(along, LayoutPieceSetting.NewTabPalette));
        Assert.True(Offers(along, LayoutPieceSetting.AddressPalette));
        var side = Applied(app, LayoutPreset.Sidebar);
        var described = Described(app, side, Piece(side, LayoutPieceKind.AddressField).Id);
        Assert.True(Offers(described, LayoutPieceSetting.AddressDisplay));
        Assert.False(Offers(described, LayoutPieceSetting.NewTabPalette));
        Assert.False(Offers(described, LayoutPieceSetting.AddressPalette));
    }

    [Fact]
    public void OpenTabsOfferTheirTitleOnlyDownAWideSideAndTheSwitchTurnsIt() {
        using var app = new CrestApp();
        foreach (var preset in new[] { LayoutPreset.TabStrip, LayoutPreset.Icons }) {
            var elsewhere = Applied(app, preset);
            Assert.False(Offers(Described(app, elsewhere, Piece(elsewhere, LayoutPieceKind.OpenTabs).Id), LayoutPieceSetting.HidesTitle));
        }
        var layout = Applied(app, LayoutPreset.Sidebar);
        var tabs = Piece(layout, LayoutPieceKind.OpenTabs).Id;
        var hides = Control<LayoutSwitchControl>(Described(app, layout, tabs), LayoutPieceSetting.HidesTitle);
        Assert.False(hides.IsOn);
        var changed = Layout(app.Send(hides.Toggle.Single()));
        Assert.True(Control<LayoutSwitchControl>(Described(app, changed, tabs), LayoutPieceSetting.HidesTitle).IsOn);
    }

    [Fact]
    public void APieceThatStopsGrowingKeepsTheSizeItStandsAt() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TabStrip);
        var tabs = Piece(layout, LayoutPieceKind.OpenTabs).Id;
        double Stands(DeviceLayout shown) => app.Query(Drawn(shown, 1280)).Pieces.Single(piece => piece.Id == tabs).Frame.Width;
        var grows = Control<LayoutSwitchControl>(Described(app, layout, tabs), LayoutPieceSetting.Grows);
        Assert.True(grows.IsOn);
        var held = Layout(app.Send(grows.Toggle.Single()));
        Assert.False(held.Piece(tabs)!.Grows);
        var pitch = app.Query(Drawn(held, 1280)).Pieces.Single(piece => piece.Id == tabs).Resizing.Pitch;
        Assert.InRange(Stands(held), Stands(layout) - pitch, Stands(layout));

        // Turned back, it takes the room that is left again.
        var again = Layout(app.Send(Control<LayoutSwitchControl>(Described(app, held, tabs), LayoutPieceSetting.Grows).Toggle.Single()));
        Assert.Equal(Stands(layout), Stands(again), 3);
    }

    [Fact]
    public void AChoiceOfHowCrestLooksShowsWhatTheDeviceKeeps() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.Sidebar);
        var pins = Piece(layout, LayoutPieceKind.PinnedTabs).Id;
        var fills = Control<LayoutSwitchControl>(Described(app, layout, pins), LayoutPieceSetting.PinsFillRow);
        app.Send(fills.Toggle.Single());
        Assert.Equal(!fills.IsOn, Control<LayoutSwitchControl>(Described(app, layout, pins), LayoutPieceSetting.PinsFillRow).IsOn);

        var switcher = Piece(layout, LayoutPieceKind.SpaceSwitcher).Id;
        foreach (var index in Enumerable.Range(0, SpaceIconDisplay.All.Count)) {
            var look = Control<LayoutChoiceControl>(Described(app, layout, switcher), LayoutPieceSetting.SpaceIcons);
            foreach (var intent in look.Options[index].Choose) app.Send(intent);
            var chosen = Described(app, layout, switcher);
            Assert.Equal(index, Control<LayoutChoiceControl>(chosen, LayoutPieceSetting.SpaceIcons).Options.ToList().FindIndex(option => option.IsSelected));
            // Dots have no icons to size.
            Assert.Equal(!SpaceIconDisplay.All[index].ShowsDots, Offers(chosen, LayoutPieceSetting.IconSize));
        }
    }

    [Fact]
    public void TheButtonPickedInAGroupIsTheOneItsSettingsShow() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TopBar);
        var group = layout.Pieces().First(piece => piece.Actions is { IsGroup: true, Cells.Count: > 1 });
        LayoutGroupButtonsControl Picked(Guid? button) => Control<LayoutGroupButtonsControl>(
            app.Query(new DescribeLayoutPiece(Drawn(layout, 1280), EditFacts, group.Id, button)), LayoutPieceSetting.GroupButtons);
        foreach (var cell in group.Actions!.Cells) Assert.Equal(cell.Id, Picked(cell.Id).Picked);
        Assert.Equal(new LayoutGroupButtonsControl(null, null), Picked(null));
        Assert.Equal(new LayoutGroupButtonsControl(null, null), Picked(Guid.NewGuid()));
    }

    #endregion
}
