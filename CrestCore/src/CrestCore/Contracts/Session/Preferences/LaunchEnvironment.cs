namespace CrestCore.Contracts;

/// What the platform read from its launch environment. Each flag is already
/// parsed: a fixture flag is on only for its exact enabled marker, and an
/// update test feed only when it is a loopback address.
/// `HasNamedProfile` marks a named isolated profile, which persists its own
/// state across relaunches. These facts decide which launches must stay out
/// of the installed profile, and what a window opens with.
public sealed record LaunchEnvironment(
    bool IsTestRuntime,
    bool IsPreviewRuntime,
    bool RequestsIsolatedSession,
    bool HasNamedProfile,
    bool RequestsIsolatedCloudSync,
    bool ResetsSession,
    bool PresentsShowcase,
    bool PresentsSubSpaces,
    bool UsesInMemoryCredentials,
    bool ForcesOnboardingWelcome,
    bool ForcesDesktopSetup,
    bool ForcesMobileSetup,
    bool UsesUpdateTestFeed) {
    #region Static Variables

    /// An installed launch that asks for nothing special.
    public static LaunchEnvironment Installed { get; } = new(false, false, false, false, false, false, false, false, false, false,
        false, false, false);

    #endregion

    #region Variables

    /// Every test, preview, fixture and review launch is isolated.
    internal bool RequiresIsolation => IsTestRuntime || IsPreviewRuntime || RequestsIsolatedSession
        || RequestsIsolatedCloudSync || ResetsSession || PresentsShowcase || PresentsSubSpaces
        || UsesInMemoryCredentials || ForcesOnboardingWelcome || ForcesDesktopSetup
        || ForcesMobileSetup || UsesUpdateTestFeed;

    #endregion

    #region Actions - Launch

    /// The launch on `platform`. `preferences` are the saved ones, null when
    /// absent. `hasActiveLaunchGate` is true while first-run setup owns the
    /// initial destination. `holdsBackEveryPage` is true after launches that
    /// kept ending early, which an isolated launch or a gated one passes over.
    internal LaunchDecision Plan(DevicePlatform platform, AppPreferences? preferences, bool hasActiveLaunchGate,
        bool holdsBackEveryPage) {
        bool isolated = RequiresIsolation;
        bool holds = holdsBackEveryPage && !isolated && !hasActiveLaunchGate;
        return new(isolated, isolated && !HasNamedProfile, !IsTestRuntime,
            Startup(platform, isolated, preferences ?? AppPreferences.Default, hasActiveLaunchGate, holds), holds);
    }

    /// The mobile showcase always opens on the Start Page. Setup and isolated
    /// launches restore the last active tab so a fixture opens where it was
    /// staged; everyone else returns to the tab they were on while Crest
    /// reopens their tabs or on a platform that `ReturnsToLastTab`, or gets
    /// the startup they chose. Starting on a new tab, which a person turns on,
    /// comes first, and the Start Page next while the launch holds back every
    /// page.
    private StartupBehavior Startup(DevicePlatform platform, bool isolated, AppPreferences preferences, bool hasActiveLaunchGate,
        bool holdsBackEveryPage) {
        if (platform.Setup.ShowcaseOpensStartPage && PresentsShowcase) return StartupBehavior.ShowStartPage;
        if (hasActiveLaunchGate || isolated) return StartupBehavior.LastActiveTab;
        if (preferences.Startup.OpensNewTab) return preferences.Startup;
        if (holdsBackEveryPage) return StartupBehavior.ShowStartPage;
        return preferences.ReopensLoadedTabs || platform.ReturnsToLastTab ? StartupBehavior.LastActiveTab : preferences.Startup;
    }

    #endregion
}
