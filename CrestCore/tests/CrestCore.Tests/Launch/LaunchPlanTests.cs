using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

namespace CrestCore.Tests;

public sealed class LaunchPlanTests {
    private static readonly string[] FixtureFlags = [
        "testRuntime", "previewRuntime", "isolatedSession", "isolatedCloudSync", "resetSession", "showcase",
        "subSpaces", "inMemoryCredentials", "onboardingWelcome", "desktopSetup", "mobileSetup", "updateTestFeed"
    ];

    /// A launch environment with the named flags on.
    private static LaunchEnvironment Environment(params string[] enabled) {
        bool On(string flag) => enabled.Contains(flag);
        return new(On("testRuntime"), On("previewRuntime"), On("isolatedSession"), On("namedProfile"), On("isolatedCloudSync"),
            On("resetSession"), On("showcase"), On("subSpaces"), On("inMemoryCredentials"), On("onboardingWelcome"), On("desktopSetup"),
            On("mobileSetup"), On("updateTestFeed"));
    }

    /// The plan the core answers before any session exists.
    private static LaunchDecision Plan(LaunchEnvironment environment, DevicePlatform? platform = null) =>
        new StandaloneAnswers().Query(new LaunchIsolation(platform ?? DevicePlatform.Desktop, environment));

    [Fact]
    public void EveryTestAndFixtureLaunchStaysOutOfTheInstalledProfile() {
        foreach (var flag in FixtureFlags)
            Assert.True(Plan(Environment(flag)).RequiresIsolation, flag);
        var installed = Plan(Environment());
        Assert.False(installed.RequiresIsolation);
        Assert.False(installed.UsesEphemeralProfileStorage);
        // A profile name alone never isolates; it only keeps an isolated launch's storage.
        Assert.False(Plan(Environment("namedProfile")).RequiresIsolation);
    }

    /// The first launch stores the Start Page, chosen or not, so an iPhone,
    /// iPad or Apple Vision Pro returns to its last tab over it. A desktop,
    /// where a person can choose it, opens on it.
    [Fact]
    public void AHandheldReturnsToItsLastTabUnlessItStartsOnANewOneOrKeepsEndingEarly() {
        StartupBehavior Startup(DevicePlatform platform, StartupBehavior stored, bool holdsBack = false) =>
            Environment().Plan(platform, AppPreferences.Default with { Startup = stored }, hasActiveLaunchGate: false, holdsBack).Startup;
        Assert.Equal(StartupBehavior.LastActiveTab, Startup(DevicePlatform.Mobile, StartupBehavior.ShowStartPage));
        Assert.Equal(StartupBehavior.NewTab, Startup(DevicePlatform.Mobile, StartupBehavior.NewTab));
        Assert.Equal(StartupBehavior.ShowStartPage, Startup(DevicePlatform.Mobile, StartupBehavior.ShowStartPage, holdsBack: true));
        foreach (var desktop in new[] { DevicePlatform.Desktop, DevicePlatform.Windows })
            Assert.Equal(StartupBehavior.ShowStartPage, Startup(desktop, StartupBehavior.ShowStartPage));
    }

}
