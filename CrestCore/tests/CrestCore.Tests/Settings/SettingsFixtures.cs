using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A device whose settings pages a test opens, and what those pages list.
internal static class SettingsFixtures {
    #region Static Variables

    public static TheoryData<string> SettingsPlatforms { get; } = [.. DevicePlatform.All.Select(platform => platform.Name)];

    #endregion

    #region Actions - Opening

    /// A device of `platform` over a session of two Spaces, whose engine
    /// offers `capabilities` beside the ones every engine must, every one
    /// unless named.
    internal static TestDevice SettingsDevice(DevicePlatform platform, IReadOnlyList<EngineCapability>? capabilities = null) {
        var device = new TestDevice(TwoSpaceSession(), platform: platform);
        device.Register([.. capabilities ?? EngineCapability.All.Except(EngineCapability.Required)]);
        return device;
    }

    /// The page `destination` describes on a system that offers every
    /// operating-system feature.
    internal static SettingsPageContentAnswer SettingsPage(TestDevice device, SettingsDestination destination) =>
        device.Query(new SettingsPageContent(destination, device.Workspace, OperatingSystemFeature.All));

    #endregion

    #region Actions - Reading

    internal static SettingsPageSection Section(SettingsPageContentAnswer page, SettingsSection section) =>
        Assert.Single(page.Sections, candidate => candidate.Section == section);

    internal static SettingsRow Row(SettingsPageContentAnswer page, SettingsItem item) =>
        Assert.Single(page.Sections.SelectMany(section => section.Rows), row => row.Item == item);

    internal static void AssertLayout(IReadOnlyList<(SettingsSection Section, SettingsItem[] Items)> expected,
        SettingsPageContentAnswer page) {
        Assert.Equal(expected.Select(section => section.Section), page.Sections.Select(section => section.Section));
        Assert.All(expected.Zip(page.Sections),
            pair => Assert.Equal(pair.First.Items, pair.Second.Rows.Select(row => row.Item)));
    }

    #endregion
}
