namespace CrestCore.Contracts;

/// Whether a platform offers updates and release notes, and which releases it accepts.
internal sealed class UpdateRules {
    #region Static Variables

    private const string ReleaseNotesRoot = "https://crestbrowser.com/releases";

    #endregion

    #region Variables

    /// Whether Crest checks for and installs its own updates on this platform,
    /// as the Mac and Windows do; on iPhone and iPad, the App Store and
    /// TestFlight deliver updates.
    internal bool SupportsSoftwareUpdates { get; }

    /// Whether the first window of a launch that follows an update opens the
    /// release's notes, as the Mac and Windows do. On iPhone and iPad, the App
    /// Store and TestFlight say what changed, so a launch opens none and About
    /// still links to them.
    internal bool OpensReleaseNotesAfterUpdate { get; }

    /// Whether the updater forgets the channel the person chose when a build
    /// packaged for another channel replaces the one they chose it in, and
    /// follows the new build's channel.
    internal bool ResetsChannelWhenRepackaged { get; }

    /// Whether the updater refuses a release whose shown version is not newer
    /// than the running one's, where both spell comparable versions, even when
    /// its build number is greater.
    internal bool RefusesOlderDisplayedVersion { get; }

    private string ReleasePagePlatform { get; }
    private ReleasePageChannel DefaultReleasePageChannel { get; }
    private IReadOnlyList<ReleasePageChannel> ReleasePageChannels { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal UpdateRules(
        bool supportsSoftwareUpdates,
        bool opensReleaseNotesAfterUpdate,
        bool resetsChannelWhenRepackaged,
        bool refusesOlderDisplayedVersion,
        string releasePagePlatform,
        ReleasePageChannel defaultReleasePageChannel,
        IReadOnlyList<ReleasePageChannel> releasePageChannels) {
        SupportsSoftwareUpdates = supportsSoftwareUpdates;
        OpensReleaseNotesAfterUpdate = opensReleaseNotesAfterUpdate;
        ResetsChannelWhenRepackaged = resetsChannelWhenRepackaged;
        RefusesOlderDisplayedVersion = refusesOlderDisplayedVersion;
        ReleasePagePlatform = releasePagePlatform;
        DefaultReleasePageChannel = defaultReleasePageChannel;
        ReleasePageChannels = releasePageChannels;
    }

    #endregion

    #region Actions - Release Pages

    /// The page of a release on the update channel that shipped it, or on
    /// this platform's default when the build names no matching channel.
    internal string ReleaseNotesAddress(string version, string? channel) {
        var releaseChannel = ReleasePageChannels.FirstOrDefault(candidate => candidate.Matches(channel))
            ?? DefaultReleasePageChannel;
        var path = $"{ReleaseNotesRoot}/{ReleasePagePlatform}/{releaseChannel.Name}/";
        return version is "" or "." or ".." ? path : $"{path}{Uri.EscapeDataString(version)}/";
    }

    #endregion
}
