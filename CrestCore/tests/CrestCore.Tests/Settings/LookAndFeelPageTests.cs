using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SettingsFixtures;

namespace CrestCore.Tests;

/// The Appearance page and its More Customization page the core describes:
/// which rows wait on another choice, that every row's commit changes its own
/// choice and its reset puts it back, that a group's Reset puts back only the
/// rows its page shows, and that Reset All asks first and puts every
/// Appearance choice back.
public sealed class LookAndFeelPageTests {
    #region Actions - Rows That Wait

    /// Space icon sizing shows only while Space icons are icons, and the
    /// size waits while the switcher fits its icons to the sidebar; the
    /// selected tab's opacity and pin tint wait while it lies on the material.
    [Fact]
    public void MoreCustomizationRowsWaitOnTheChoicesTheyDependOn() {
        using var device = SettingsDevice(DevicePlatform.Desktop);
        Assert.False(Row(SettingsPage(device, SettingsDestination.MoreCustomization), SettingsItem.SpaceIconScale).IsEnabled);

        device.Send(new ChooseSpaceIconSizing(SpaceIconSizing.Manual));
        device.Send(new ChooseSelectedTabStyle(SelectedTabStyle.Material));
        var more = SettingsPage(device, SettingsDestination.MoreCustomization);
        Assert.True(Row(more, SettingsItem.SpaceIconScale).IsEnabled);
        Assert.False(Row(more, SettingsItem.SelectedTabOpacity).IsEnabled);
        Assert.False(Row(more, SettingsItem.TintsSelectedPins).IsEnabled);

        device.Send(new ChooseSpaceIconDisplay(SpaceIconDisplay.Dots));
        Assert.DoesNotContain(SettingsPage(device, SettingsDestination.MoreCustomization).Sections,
            section => section.Section == SettingsSection.SpaceIcons);
    }

    #endregion

    #region Actions - Appearance Commits and Resets

    /// Every row of both pages with a control the core describes changes its
    /// own choice, after which it answers a reset that puts it back.
    [Theory]
    [MemberData(nameof(SettingsPlatforms), MemberType = typeof(SettingsFixtures))]
    public void EveryAppearanceRowChangesItsOwnChoiceAndItsResetPutsItBack(string platformName) {
        using var device = SettingsDevice(DevicePlatform.Named(platformName)!);
        foreach (var destination in new[] { SettingsDestination.LookAndFeel, SettingsDestination.MoreCustomization }) {
            var items = SettingsPage(device, destination).Sections.SelectMany(section => section.Rows)
                .Where(row => row.Control is not (SettingsSurfaceControl or SettingsActionControl or SettingsDestinationControl))
                .Select(row => row.Item).ToList();
            foreach (var item in items) {
                var row = Row(SettingsPage(device, destination), item);
                Assert.Null(row.Reset);
                device.Send(AppearanceChange(row.Control));

                var moved = Row(SettingsPage(device, destination), item);
                Assert.NotEqual(AppearanceValue(row.Control), AppearanceValue(moved.Control));
                device.Send(Assert.IsType<SettingsImmediateCommit>(moved.Reset).Intent);

                var restored = Row(SettingsPage(device, destination), item);
                Assert.Equal(AppearanceValue(row.Control), AppearanceValue(restored.Control));
                Assert.Null(restored.Reset);
            }
        }
    }

    /// The Material slider names each position by its material and chooses
    /// the material at the position picked.
    [Fact]
    public void TheMaterialSliderChoosesTheMaterialAtThePositionPicked() {
        using var device = SettingsDevice(DevicePlatform.Desktop);
        var material = Assert.IsType<SettingsNumberControl>(
            Row(SettingsPage(device, SettingsDestination.MoreCustomization), SettingsItem.SurfaceMaterial).Control);
        Assert.Equal(SurfaceMaterial.All.Select(choice => new SettingsSurfaceMaterialText(choice)), material.Readouts);

        device.Send(new SetSettingsNumber(material.Target, 3.6));

        var thickest = Assert.IsType<SettingsNumberControl>(
            Row(SettingsPage(device, SettingsDestination.MoreCustomization), SettingsItem.SurfaceMaterial).Control);
        Assert.Equal(new SettingsSurfaceMaterialText(SurfaceMaterial.UltraThick), thickest.Readout);
    }

    /// The corner radius reads as the preset within reach of it, notes
    /// "Custom" while none is, and resets to the standard radius.
    [Fact]
    public void TheCornerRadiusNotesCustomBetweenPresetsAndResetsToTheStandard() {
        using var device = SettingsDevice(DevicePlatform.Mobile);
        device.Send(new SetAppearanceNumber(AppearanceNumber.CornerRadius, 20));

        var custom = Row(SettingsPage(device, SettingsDestination.LookAndFeel), SettingsItem.CornerRadius);
        Assert.Equal(new SettingsRowNote(new SettingsLabelText(SettingsLabel.CustomValue), Applies: true, KeepsRoom: false), custom.Note);
        Assert.DoesNotContain(Assert.IsType<SettingsSegmentedControl>(custom.Control).Options, option => option.IsSelected);
        device.Send(Assert.IsType<SettingsImmediateCommit>(custom.Reset).Intent);

        var restored = Row(SettingsPage(device, SettingsDestination.LookAndFeel), SettingsItem.CornerRadius);
        Assert.Null(restored.Note);
        Assert.Equal(new SettingsCornerRadiusPresetText(CornerRadiusPreset.Round),
            Assert.Single(Assert.IsType<SettingsSegmentedControl>(restored.Control).Options, option => option.IsSelected).Title);
    }

    /// The accent row's reset lets tabs and the address field follow each
    /// Space's accent again, and the layout cards' puts back the layout a
    /// device starts with.
    [Fact]
    public void TheRowsDrawnByHandAnswerResetsThatPutTheirChoicesBack() {
        using var device = SettingsDevice(DevicePlatform.Windows);
        device.Send(new SetAppearanceAccent(new BrandColor(0.2, 0.4, 0.6)));
        device.Send(new ApplyLayoutPreset(LayoutPreset.TabStrip, ExpectedRevision: 0));

        var page = SettingsPage(device, SettingsDestination.LookAndFeel);
        foreach (var item in new[] { SettingsItem.FollowsSpaceAccent, SettingsItem.WindowLayout })
            device.Send(Assert.IsType<SettingsImmediateCommit>(Row(page, item).Reset).Intent);

        var appearance = device.Query(new DeviceAppearanceOf());
        Assert.Null(appearance.Tabs.Color);
        Assert.Null(appearance.Address.Color);
        Assert.Equal(LayoutPreset.Sidebar, Assert.Single(device.Query(new OfferLayoutPresets()).Presets, offer => offer.IsCurrent).Preset);
        Assert.All(SettingsPage(device, SettingsDestination.LookAndFeel).Sections, section => Assert.Null(section.Reset));
    }

    /// A group's Reset on Appearance puts back the moved rows Appearance
    /// shows and leaves those More Customization shows, whose own group's
    /// Reset puts them back.
    [Fact]
    public void AGroupsResetPutsBackOnlyTheRowsItsPageShows() {
        using var device = SettingsDevice(DevicePlatform.Desktop);
        device.Send(new SetAppearanceNumber(AppearanceNumber.TabSize, 1.2));
        device.Send(new ChoosePinLayout(PinLayout.OnePerRow));
        device.Send(new SetAppearanceSwitch(AppearanceSwitch.PinsFillRow, IsOn: true));

        var tabs = Section(SettingsPage(device, SettingsDestination.LookAndFeel), SettingsSection.TabsAndPins);
        var reset = Assert.IsType<SettingsSequenceCommit>(tabs.Reset);
        device.Send(Assert.IsType<SettingsImmediateCommit>(Assert.Single(reset.Commits)).Intent);
        Assert.Null(Section(SettingsPage(device, SettingsDestination.LookAndFeel), SettingsSection.TabsAndPins).Reset);

        // The Mac's layout editor holds how pins fill their rows, so neither
        // page shows those rows or puts them back.
        Assert.Null(Section(SettingsPage(device, SettingsDestination.MoreCustomization), SettingsSection.TabsAndPins).Reset);
        var appearance = device.Query(new DeviceAppearanceOf());
        Assert.Equal((1.0, PinLayout.OnePerRow, true), (appearance.TabSize, appearance.PinLayout, appearance.PinsFillRow));
    }

    /// Reset All asks first, in the core's words, and its intent puts every
    /// Appearance choice back, leaving Peek's and picture in picture's, set
    /// elsewhere, as they were.
    [Fact]
    public void ResetAllAsksFirstAndPutsEveryAppearanceChoiceBack() {
        using var device = SettingsDevice(DevicePlatform.Desktop);
        device.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, IsOn: true));
        device.Send(new SetAppearanceAccent(new BrandColor(0.2, 0.4, 0.6)));
        device.Send(new ChooseSurfaceMaterial(SurfaceMaterial.Thin));
        device.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top));
        device.Send(new SetAppearanceSwitch(AppearanceSwitch.GroupsShowBorders, IsOn: true));
        device.Send(new SetAppearanceNumber(AppearanceNumber.PeekSize, 0.9));

        var action = Assert.IsType<SettingsActionControl>(
            Row(SettingsPage(device, SettingsDestination.LookAndFeel), SettingsItem.ResetLookAndFeel).Control);
        var question = Assert.IsType<SettingsConfirmedCommit>(action.Action);
        Assert.Equal(new SettingsLabelText(SettingsLabel.ResetLookAndFeelQuestion), question.Title);
        Assert.True(question.IsDestructive);
        device.Send(question.Intent);

        Assert.Equal(DeviceAppearance.Default with { PeekSize = 0.9 }, device.Query(new DeviceAppearanceOf()));
        foreach (var destination in new[] { SettingsDestination.LookAndFeel, SettingsDestination.MoreCustomization }) {
            var page = SettingsPage(device, destination);
            Assert.All(page.Sections, section => Assert.Null(section.Reset));
            Assert.All(page.Sections.SelectMany(section => section.Rows), row => Assert.Null(row.Reset));
        }
    }

    #endregion

    #region Actions - Appearance Fixtures

    /// This device's appearance, as the core keeps it.
    private sealed record DeviceAppearanceOf : Query<DeviceAppearance> {
        #region Actions - Answering

        internal override DeviceAppearance Answer(CrestApp app) => app.Device.Appearance;

        #endregion
    }

    /// The intent that moves a row off the choice its control shows: a switch
    /// turned, the first option not chosen, or a slider at whichever end its
    /// value is farther from.
    private static Intent AppearanceChange(SettingsControl control) {
        if (control is SettingsSwitchControl toggle) return Assert.IsType<SettingsImmediateCommit>(toggle.Toggle).Intent;
        if (control is SettingsSegmentedControl segmented) return FirstUnchosen(segmented.Options);
        if (control is SettingsMenuControl menu) return FirstUnchosen(menu.Options);
        var number = Assert.IsType<SettingsNumberControl>(control);
        return new SetSettingsNumber(number.Target,
            number.Value - number.Minimum > number.Maximum - number.Value ? number.Minimum : number.Maximum);
    }

    private static Intent FirstUnchosen(IReadOnlyList<SettingsOption> options) =>
        Assert.IsType<SettingsImmediateCommit>(options.First(option => !option.IsSelected).Select).Intent;

    /// The choice a control shows: a switch on or off, the chosen option, or
    /// a slider's value.
    private static string AppearanceValue(SettingsControl control) {
        if (control is SettingsSwitchControl toggle) return toggle.IsOn.ToString();
        if (control is SettingsSegmentedControl segmented) return Chosen(segmented.Options);
        if (control is SettingsMenuControl menu) return Chosen(menu.Options);
        return Assert.IsType<SettingsNumberControl>(control).Value.ToString(System.Globalization.CultureInfo.InvariantCulture);
    }

    private static string Chosen(IReadOnlyList<SettingsOption> options) =>
        options.ToList().FindIndex(option => option.IsSelected).ToString(System.Globalization.CultureInfo.InvariantCulture);

    #endregion
}
