using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SettingsFixtures;

namespace CrestCore.Tests;

/// The About and Advanced pages the core describes: what Feature Flags needs,
/// and the platform actions each support link and Setup action requests.
public sealed class AboutAndAdvancedPageTests {
    #region Actions - Engine Capabilities

    [Fact]
    public void FeatureFlagsRowIsAbsentWhenNoEngineOffersFeatureFlags() {
        using var device = SettingsDevice(DevicePlatform.Windows, capabilities: []);
        var advanced = SettingsPage(device, SettingsDestination.Advanced);

        Assert.DoesNotContain(advanced.Sections, section => section.Section == SettingsSection.FeatureFlags);
    }

    #endregion

    #region Actions - Support Links and Setup Actions

    [Fact]
    public void EachSupportLinkActionAsksTheWindowInUseToOpenItsCoreAddress() {
        using var device = SettingsDevice(DevicePlatform.Windows);
        var about = SettingsPage(device, SettingsDestination.About);

        foreach (var (item, link) in new[] {
            (SettingsItem.ShareFeedback, SupportLink.Feedback),
            (SettingsItem.ReportIssue, SupportLink.Issues),
            (SettingsItem.ViewRoadmap, SupportLink.Roadmap)
        }) {
            var control = Assert.IsType<SettingsLinkControl>(Row(about, item).Control);

            var changes = device.Send(Assert.IsType<SettingsImmediateCommit>(control.Open).Intent);

            var requested = Assert.Single(changes.OfType<PlatformActionRequested>());
            Assert.Equal(new PlatformActionRequested(WindowId: null, new OpenWebLink(link.Url)), requested);
        }

        Assert.Equal("https://www.reddit.com/r/CrestBrowser", SupportLink.Feedback.Url);
        Assert.Equal("https://github.com/crest-browser/Crest/issues/new/choose", SupportLink.Issues.Url);
        Assert.Equal("https://github.com/orgs/crest-browser/projects/1", SupportLink.Roadmap.Url);
    }

    [Fact]
    public void EachSetupActionAsksTheWindowInUseToPresentItsSetupEntry() {
        using var device = SettingsDevice(DevicePlatform.Desktop);
        var advanced = SettingsPage(device, SettingsDestination.Advanced);

        foreach (var (item, entry) in new[] {
            (SettingsItem.RerunOnboarding, SetupEntry.Rerun),
            (SettingsItem.ReviewAndCustomizeSetup, SetupEntry.ManualSetup),
            (SettingsItem.ImportFromAnotherBrowser, SetupEntry.ImportBrowser)
        }) {
            var control = Assert.IsType<SettingsActionControl>(Row(advanced, item).Control);
            Assert.Equal((null, false), (control.Symbol, control.IsDestructive));

            var changes = device.Send(Assert.IsType<SettingsImmediateCommit>(control.Action).Intent);

            var requested = Assert.Single(changes.OfType<PlatformActionRequested>());
            Assert.Equal(new PlatformActionRequested(WindowId: null, new PresentSetup(entry)), requested);
        }
    }

    #endregion
}
