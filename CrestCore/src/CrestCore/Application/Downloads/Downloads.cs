using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The downloads area: this run's download ledger and the changes each
/// download intent publishes. An event that does not apply to a record's
/// phase publishes nothing. Nothing here is persisted or synced. Each record
/// is published as its row shows it on this device. A download that finishes is
/// announced as it does, once.
public sealed class Downloads {
    #region Variables

    private readonly DownloadLedger ledger = new();
    private readonly Device device;
    private readonly DevicePlatform platform;
    /// When this run began. A download from before it is not news.
    private readonly DateTimeOffset began;

    /// This run's downloads.
    internal DownloadLedger Ledger => ledger;

    #endregion

    #region Constructors

    internal Downloads(Device device, DateTimeOffset began) {
        this.device = device;
        platform = device.Platform;
        this.began = began;
    }

    #endregion

    #region Actions - Intents

    /// Runs one download intent, publishing each download it changed or removed.
    public void Handle(DownloadIntent intent, ChangeFeed changes) => intent.Apply(this, changes);

    /// Publishes `download` where the ledger holds it, when an event applied.
    internal void Updated(DownloadState? download, ChangeFeed changes) {
        if (download is not null) changes.Publish(Published(download, ledger.IndexOf(download.Id)));
    }

    /// The change that gives a read model `download` at `position`.
    internal DownloadUpdated Published(DownloadState download, int position) =>
        new(DownloadRowPresentation.Of(download, platform), position);

    /// Publishes `download`, which just finished, and has it announced: by the
    /// app, or on a platform whose notices belong to a window, by each window
    /// that shows a Space of its profile. A file of a private or locked Space
    /// is never named.
    internal void Finished(DownloadState? download, ChangeFeed changes) {
        Updated(download, changes);
        if (download is null || download.CreatedAt < began || !device.MayNameFilesOf(download.ProfileId)) return;
        var announcement = new AnnounceFinishedDownload(download.Id, DownloadDestination.Reaches(download));
        IEnumerable<Guid?> windows = platform.Downloads.AnnouncesInWindowsOnItsSpace
            ? device.WindowsShowingProfile(download.ProfileId).Select(window => (Guid?)window)
            : [null];
        foreach (var window in windows) changes.Publish(new PlatformActionRequested(window, announcement));
    }

    /// Publishes the downloads the ledger let go, when there are any.
    internal static void Removed(IReadOnlyList<Guid> downloadIds, ChangeFeed changes) {
        if (downloadIds.Count > 0) changes.Publish(new DownloadsRemoved(downloadIds));
    }

    /// Removes the finished, canceled, failed and blocked records of the
    /// profiles `spaces` browse in whose age at `now` strictly exceeds their
    /// Space's download retention, publishing those it let go. When several
    /// Spaces share a profile the shortest retention wins; a profile with no
    /// limit keeps its records.
    internal void Expire(IEnumerable<SpaceState> spaces, DateTimeOffset now, ChangeFeed changes) =>
        Removed(ledger.RemoveExpired([.. spaces.Select(space => new DownloadRetention(space.ProfileId,
            space.Settings.BrowsingPreferences.DataRetention.Downloads.Lifetime))], now), changes);

    #endregion

    #region Actions - Queries

    /// How many downloads are still in progress.
    public int LiveCount => ledger.Items.Count(download => download.Phase.IsLive);

    /// The file the download `downloadId` finished in, as its record names
    /// it: a path or a file address. Null while the ledger holds no such
    /// download, or it has not finished or was never saved.
    internal string? FinishedFile(Guid downloadId) =>
        ledger.Items.FirstOrDefault(download => download.Id == downloadId) is { } download
            && DownloadDestination.Reaches(download)
            ? download.Destination
            : null;

    internal DownloadProgressReading Answer(DownloadProgress query) {
        ArgumentNullException.ThrowIfNull(query);
        return (query.Estimator ?? DownloadTransferEstimator.Initial).Sample(query.CompletedUnitCount, query.TotalUnitCount,
            query.FractionCompleted, query.IsPaused, query.Uptime);
    }

    public DownloadRiskVerdict Answer(DownloadRisk query) {
        ArgumentNullException.ThrowIfNull(query);
        var assessment = DownloadRiskAssessment.Of(query.Facts);
        return new(assessment, assessment.RequiresConfirmation(query.IsUserInitiated));
    }

    #endregion
}
