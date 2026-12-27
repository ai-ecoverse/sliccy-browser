using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.SettingsFixtures;

namespace CrestCore.Tests;

/// The Ad Blocking, Shortcuts and Feature Flags pages the core describes:
/// how blocking off disables every row below the level, how customizing a
/// filter list puts Customized beside the level and gives its row a reset,
/// which surfaces each platform and engine offers, and what every commit and
/// validation query sends.
public sealed class AdBlockingShortcutsAndFeatureFlagsPageTests {
    #region Actions - Ad Blocking

    [Fact]
    public void AdBlockingLevelCommitsChangeLevelAndDisableRowsBelowWhenOff() {
        using var device = SettingsDevice(DevicePlatform.Windows);

        var initial = SettingsPage(device, SettingsDestination.AdBlocking);
        var levelControl = Assert.IsType<SettingsSegmentedControl>(Row(initial, SettingsItem.ContentBlockingLevel).Control);
        Assert.Equal([false, true, false], levelControl.Options.Select(option => option.IsSelected));
        Assert.All(initial.Sections.Skip(1).SelectMany(section => section.Rows), row => Assert.True(row.IsEnabled));

        // Choosing Strict updates selection and summary footnote.
        device.Send(Assert.IsType<SettingsImmediateCommit>(levelControl.Options[2].Select).Intent);
        var strict = SettingsPage(device, SettingsDestination.AdBlocking);
        Assert.Equal(new SettingsContentBlockingLevelSummaryText(ContentBlockingLevel.Strict),
            Section(strict, SettingsSection.ContentBlockingLevel).Footer);
        Assert.Equal([false, false, true],
            Assert.IsType<SettingsSegmentedControl>(Row(strict, SettingsItem.ContentBlockingLevel).Control).Options
                .Select(option => option.IsSelected));

        // Choosing Off keeps the level row enabled and disables every row below it.
        var strictControl = Assert.IsType<SettingsSegmentedControl>(Row(strict, SettingsItem.ContentBlockingLevel).Control);
        device.Send(Assert.IsType<SettingsImmediateCommit>(strictControl.Options[0].Select).Intent);
        var off = SettingsPage(device, SettingsDestination.AdBlocking);
        Assert.Equal(new SettingsContentBlockingLevelSummaryText(ContentBlockingLevel.Off),
            Section(off, SettingsSection.ContentBlockingLevel).Footer);
        Assert.True(Row(off, SettingsItem.ContentBlockingLevel).IsEnabled);
        Assert.All(off.Sections.Skip(1).SelectMany(section => section.Rows), row => Assert.False(row.IsEnabled));
    }

    [Fact]
    public void CustomizingAFilterListNotesCustomizedOnTheLevelWhoseResetChoosesTheLevelAgain() {
        using var device = SettingsDevice(DevicePlatform.Windows);
        var level = Row(SettingsPage(device, SettingsDestination.AdBlocking), SettingsItem.ContentBlockingLevel);
        var note = new SettingsRowNote(new SettingsLabelText(SettingsLabel.Customized), Applies: false, KeepsRoom: true);
        Assert.Equal((note, null), (level.Note, level.Reset));

        device.Send(new SetFilterList(FilterList.EasyList, IsOn: false));
        var customized = Row(SettingsPage(device, SettingsDestination.AdBlocking), SettingsItem.ContentBlockingLevel);

        Assert.Equal(note with { Applies = true }, customized.Note);
        Assert.Null(customized.Subtitle);
        var resetIntent = Assert.IsType<SettingsImmediateCommit>(customized.Reset).Intent;
        Assert.Equal(new SetContentBlockingLevel(ContentBlockingLevel.Balanced), resetIntent);

        device.Send(resetIntent);
        var restored = Row(SettingsPage(device, SettingsDestination.AdBlocking), SettingsItem.ContentBlockingLevel);
        Assert.Equal((note, null), (restored.Note, restored.Reset));
    }

    [Fact]
    public void CheckingCustomFilterListReportsInvalidAddressAndListLimit() {
        using var device = SettingsDevice(DevicePlatform.Windows);

        var invalid = Assert.IsType<CustomFilterListRejected>(device.Query(new CheckCustomFilterList("http://example.com/list.txt")));
        Assert.Equal(new SettingsLabelText(SettingsLabel.EnterHttpsAddress), invalid.Message);

        Assert.IsType<CustomFilterListReady>(device.Query(new CheckCustomFilterList("https://example.com/list.txt")));

        for (int index = 0; index < Device.MaximumCustomFilterLists; index++) {
            device.Send(new AddCustomFilterList(Guid.NewGuid(), $"https://example.com/list-{index}.txt"));
        }

        var full = Assert.IsType<CustomFilterListRejected>(device.Query(new CheckCustomFilterList("https://example.com/extra.txt")));
        Assert.Equal(new SettingsCountText(SettingsLabel.CustomFilterListLimitReached, Device.MaximumCustomFilterLists),
            full.Message);
    }

    #endregion

    #region Actions - Shortcuts

    [Fact]
    public void ShortcutsPageOffersItsSurfaceOnMacAndWindowsOnly() {
        using var mac = SettingsDevice(DevicePlatform.Desktop);
        AssertLayout([(SettingsSection.Shortcuts, [SettingsItem.Shortcuts])],
            SettingsPage(mac, SettingsDestination.Shortcuts));

        using var windows = SettingsDevice(DevicePlatform.Windows);
        AssertLayout([(SettingsSection.Shortcuts, [SettingsItem.Shortcuts])],
            SettingsPage(windows, SettingsDestination.Shortcuts));

        using var mobile = SettingsDevice(DevicePlatform.Mobile);
        Assert.Empty(SettingsPage(mobile, SettingsDestination.Shortcuts).Sections);
    }

    /// The Windows key's shortcuts are the system's, and ⌃ is a key like any other on a Mac.
    [Fact]
    public void AShortcutNeverHoldsTheWindowsKey() {
        var keys = new KeyCombination("4", IsSpecialKey: false, ShortcutModifiers.Command | ShortcutModifiers.Control);
        using var windows = SettingsDevice(DevicePlatform.Windows);
        Assert.Equal(new InvalidShortcut(keys), Assert.Throws<Rejected>(() =>
            windows.Send(new AssignShortcut(BrowserCommand.ReloadPage, keys))).Rejection);
        Assert.IsType<InvalidShortcut>(Assert.Throws<Rejected>(() =>
            windows.Send(new AssignNumberedShortcuts(NumberedSelectionTarget.Tab, keys.Modifiers, TakesKeys: true))).Rejection);

        using var mac = SettingsDevice(DevicePlatform.Desktop);
        mac.Send(new ReassignShortcut(BrowserCommand.ReloadPage, keys));
    }

    #endregion

    #region Actions - Feature Flags

    [Fact]
    public void MacWebKitFeatureFlagsPageOffersPerformanceControlsAndFlagSurface() {
        using var mac = SettingsDevice(DevicePlatform.Desktop);

        var full = SettingsPage(mac, SettingsDestination.FeatureFlags);
        AssertLayout([
            (SettingsSection.Performance, [SettingsItem.BackgroundTabActivity, SettingsItem.AllowsHighFrameRate]),
            (SettingsSection.EngineFeatureFlags, [SettingsItem.EngineFeatureFlags])
        ], full);

        // Without the high frame-rate OS feature, Allow 120 FPS is omitted.
        var without120 = mac.Query(new SettingsPageContent(SettingsDestination.FeatureFlags, mac.Workspace, SystemFeatures: []));
        AssertLayout([
            (SettingsSection.Performance, [SettingsItem.BackgroundTabActivity]),
            (SettingsSection.EngineFeatureFlags, [SettingsItem.EngineFeatureFlags])
        ], without120);

        // Background tab activity and Allow 120 FPS commits update PagePreferences.
        var activityControl = Assert.IsType<SettingsSegmentedControl>(Row(full, SettingsItem.BackgroundTabActivity).Control);
        Assert.Equal([true, false], activityControl.Options.Select(option => option.IsSelected));
        mac.Send(Assert.IsType<SettingsImmediateCommit>(activityControl.Options[1].Select).Intent);

        var fpsControl = Assert.IsType<SettingsSwitchControl>(Row(full, SettingsItem.AllowsHighFrameRate).Control);
        Assert.False(fpsControl.IsOn);
        mac.Send(Assert.IsType<SettingsImmediateCommit>(fpsControl.Toggle).Intent);

        var updated = SettingsPage(mac, SettingsDestination.FeatureFlags);
        Assert.Equal([false, true],
            Assert.IsType<SettingsSegmentedControl>(Row(updated, SettingsItem.BackgroundTabActivity).Control).Options
                .Select(option => option.IsSelected));
        Assert.True(Assert.IsType<SettingsSwitchControl>(Row(updated, SettingsItem.AllowsHighFrameRate).Control).IsOn);
    }

    [Fact]
    public void ChromiumFeatureFlagsPageOnMacAndWindowsOffersOnlyTheEngineFlagSurface() {
        using var macChromium = new TestDevice(TwoSpaceSession(), platform: DevicePlatform.Desktop);
        macChromium.Register(EngineKind.Chromium, EngineCapability.FeatureFlags);
        AssertLayout([(SettingsSection.EngineFeatureFlags, [SettingsItem.EngineFeatureFlags])],
            SettingsPage(macChromium, SettingsDestination.FeatureFlags));

        using var windowsChromium = new TestDevice(TwoSpaceSession(), platform: DevicePlatform.Windows);
        windowsChromium.Register(EngineKind.Chromium, EngineCapability.FeatureFlags);
        AssertLayout([(SettingsSection.EngineFeatureFlags, [SettingsItem.EngineFeatureFlags])],
            SettingsPage(windowsChromium, SettingsDestination.FeatureFlags));

        using var mobile = SettingsDevice(DevicePlatform.Mobile);
        Assert.Empty(SettingsPage(mobile, SettingsDestination.FeatureFlags).Sections);
    }

    #endregion
}
