using CrestCore.Contracts;

namespace CrestCore.Application;

/// More Customization, the fine tuning Appearance leaves out, as the Mac's
/// `BrowserLookAndFeelSettingsPane` shows it under its More Customization
/// header: each group's rows that `LookAndFeelSettingsPage` does not
/// keep on the page, in the page's order. Space icon sizing shows while Space
/// icons are icons. Each group's Reset puts back only the rows shown here.
internal sealed class MoreCustomizationSettingsPage() : SettingsPageDescription(Sections) {
    #region Static Variables

    private static readonly IReadOnlyList<SettingsSectionDescription> Sections = [
        new(SettingsSection.SpaceIcons, [
            new SwitchRowDescription(SettingsItem.FitsSpaceIcons,
                isOn: context => context.Appearance.SpaceIconSizing.FitsStrip,
                setting: (_, fits) => new ChooseSpaceIconSizing(SpaceIconSizing.All.First(sizing => sizing.FitsStrip == fits)),
                offered: LookAndFeelSettingsPage.ShowsSpaceIcons) {
                Reset = new SettingsRowReset(
                    isDefault: context => context.Appearance.SpaceIconSizing == DeviceAppearance.Default.SpaceIconSizing,
                    restoring: _ => new ChooseSpaceIconSizing(DeviceAppearance.Default.SpaceIconSizing))
            },
            new NumberRowDescription(SettingsItem.SpaceIconScale, AppearanceNumber.SpaceIconScale, SettingsReadout.Percent,
                offered: LookAndFeelSettingsPage.ShowsSpaceIcons,
                enabled: context => !context.Appearance.SpaceIconSizing.FitsStrip)
        ], offersReset: true),
        new(SettingsSection.Window, [
            new NumberRowDescription(SettingsItem.WindowBorderWidth, AppearanceNumber.WindowBorderWidth,
                SettingsReadout.PointsOrBorderless),
            new NumberRowDescription(SettingsItem.SurfaceMaterial,
                value: context => context.Appearance.SurfaceMaterial.Position,
                minimum: 0, maximum: SurfaceMaterial.All.Count - 1, step: 1, standard: DeviceAppearance.Default.SurfaceMaterial.Position,
                SettingsReadout.Material, new SettingsSurfaceMaterialTarget()),
            LookAndFeelSettingsPage.Menu(SettingsItem.SurfaceTone, SurfaceTone.All, appearance => appearance.SurfaceTone,
                tone => new SettingsSurfaceToneText(tone), tone => new ChooseSurfaceTone(tone)),
            new NumberRowDescription(SettingsItem.DarkSpaceDimming, AppearanceNumber.DarkSpaceDimming, SettingsReadout.PercentOffToFull,
                offered: context => context.Platform.Appearance.OffersDesktopWindowChoices),
            new NumberRowDescription(SettingsItem.SidebarRevealWidth, AppearanceNumber.SidebarRevealWidth, SettingsReadout.Points,
                offered: context => context.Platform.Appearance.OffersDesktopWindowChoices)
        ], offersReset: true),
        new(SettingsSection.TabsAndPins, [
            LookAndFeelSettingsPage.Switch(SettingsItem.PinsFillRow, AppearanceSwitch.PinsFillRow,
                offered: context => !context.Platform.SupportsLayoutEditor),
            LookAndFeelSettingsPage.Segments(SettingsItem.TabBorders, TabBorderScope.All, appearance => appearance.Tabs.Borders,
                scope => new SettingsTabBorderScopeText(scope), scope => new ChooseTabBorders(scope)),
            LookAndFeelSettingsPage.Switch(SettingsItem.OutlinesSelectedTabs, AppearanceSwitch.OutlinesSelectedTabs),
            LookAndFeelSettingsPage.Segments(SettingsItem.SelectedTabStyle, SelectedTabStyle.All,
                appearance => appearance.Tabs.SelectedTabStyle, style => new SettingsSelectedTabStyleText(style),
                style => new ChooseSelectedTabStyle(style)),
            new NumberRowDescription(SettingsItem.SelectedTabOpacity, AppearanceNumber.SelectedTabOpacity,
                SettingsReadout.PercentOrOpaque, enabled: LookAndFeelSettingsPage.SelectionLiesOnPaper),
            LookAndFeelSettingsPage.Switch(SettingsItem.TintsSelectedPins, AppearanceSwitch.TintsSelectedPins,
                enabled: LookAndFeelSettingsPage.SelectionLiesOnPaper),
            new NumberRowDescription(SettingsItem.PinFill, AppearanceNumber.PinFill, SettingsReadout.PercentNoneToStrong),
            new NumberRowDescription(SettingsItem.PinGlow, AppearanceNumber.PinGlow, SettingsReadout.PercentNoneToStrong),
            new NumberRowDescription(SettingsItem.HoverFill, AppearanceNumber.HoverFill, SettingsReadout.PercentNeutralToAccent)
        ], offersReset: true),
        new(SettingsSection.TabStatus, [
            LookAndFeelSettingsPage.Switch(SettingsItem.ShowsAudioVisualizer, AppearanceSwitch.ShowsAudioVisualizer)
        ], offersReset: true),
        new(SettingsSection.AddressField, [
            new NumberRowDescription(SettingsItem.AddressFill, AppearanceNumber.AddressFill, SettingsReadout.PercentNoneToStrong),
            new NumberRowDescription(SettingsItem.AddressBorder, AppearanceNumber.AddressBorder, SettingsReadout.PercentNoneToStrong),
            LookAndFeelSettingsPage.Switch(SettingsItem.UsesAccentWhenEditing, AppearanceSwitch.UsesAccentWhenEditing),
            LookAndFeelSettingsPage.Switch(SettingsItem.AnimatesIntoCommandPalette, AppearanceSwitch.AnimatesIntoCommandPalette)
        ], offersReset: true),
        new(SettingsSection.Folders, [
            LookAndFeelSettingsPage.Switch(SettingsItem.FoldersTintTitle, AppearanceSwitch.FoldersTintTitle),
            LookAndFeelSettingsPage.Switch(SettingsItem.FoldersAlwaysVisible, AppearanceSwitch.FoldersAlwaysVisible),
            LookAndFeelSettingsPage.Switch(SettingsItem.FoldersShowBorders, AppearanceSwitch.FoldersShowBorders)
        ], offersReset: true),
        new(SettingsSection.Groups, [
            LookAndFeelSettingsPage.Switch(SettingsItem.GroupsTintTitle, AppearanceSwitch.GroupsTintTitle),
            LookAndFeelSettingsPage.Switch(SettingsItem.GroupsAlwaysVisible, AppearanceSwitch.GroupsAlwaysVisible),
            LookAndFeelSettingsPage.Switch(SettingsItem.GroupsShowBorders, AppearanceSwitch.GroupsShowBorders)
        ], offersReset: true)
    ];

    #endregion
}
