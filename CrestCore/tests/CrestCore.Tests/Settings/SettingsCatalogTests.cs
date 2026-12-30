using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// The Settings catalog: the destinations and per-Space tabs that need an
/// engine capability, and the shipped accessibility identifier contract.
public sealed class SettingsCatalogTests {
    #region Actions - Engine Capabilities

    [Fact]
    public void CapabilityGatedDestinationsAndSpaceTabsFollowRegisteredEngines() {
        using var withoutCapabilities = AppWithCapabilities(DevicePlatform.Desktop, EngineCapability.Required);
        var limited = withoutCapabilities.Query(new SettingsCatalog());

        Assert.DoesNotContain(SettingsDestination.AdBlocking, limited.Leading);
        Assert.DoesNotContain(SettingsDestination.AdBlocking, limited.Offered);
        Assert.DoesNotContain(SettingsDestination.Extensions, limited.Offered);
        Assert.DoesNotContain(SettingsDestination.FeatureFlags, limited.Offered);
        Assert.DoesNotContain(SettingsSpaceTab.Extensions, limited.SpaceTabs);

        using var withCapabilities = AppWithCapabilities(DevicePlatform.Desktop, [
            .. EngineCapability.Required,
            EngineCapability.ContentBlocking,
            EngineCapability.Extensions,
            EngineCapability.FeatureFlags
        ]);
        var full = withCapabilities.Query(new SettingsCatalog());

        Assert.Contains(SettingsDestination.AdBlocking, full.Leading);
        Assert.Contains(SettingsDestination.AdBlocking, full.Offered);
        Assert.Contains(SettingsDestination.Extensions, full.Offered);
        Assert.Contains(SettingsDestination.FeatureFlags, full.Offered);
        Assert.Contains(SettingsSpaceTab.Extensions, full.SpaceTabs);
    }

    #endregion

    #region Actions - Accessibility Identifiers

    [Fact]
    public void EveryDestinationFollowsShippedAccessibilityIdentifierContract() {
        Assert.All(SettingsDestination.All, destination => {
            Assert.Equal($"settings-{destination.Name}", destination.AccessibilityIdentifier);
            Assert.Equal($"settings-form-{destination.Name}", destination.FormAccessibilityIdentifier);
        });
    }

    #endregion

    #region Actions - Fixtures

    private static CrestApp AppWithCapabilities(DevicePlatform platform, IReadOnlyList<EngineCapability> capabilities) {
        var app = new CrestApp(new AppConfiguration(null, platform));
        app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, capabilities, IsDefault: true), _ => { });
        return app;
    }

    #endregion
}
