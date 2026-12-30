using CrestCore.Application;

namespace CrestCore.Contracts;

/// Deleting a profile's data removes every record it owns, live or not. The
/// caller cancels the matching transfers.
public sealed record RemoveProfileDownloads(Guid ProfileId) : DownloadIntent {
    #region Actions - Downloads

    internal override void Apply(Downloads downloads, ChangeFeed changes) =>
        Downloads.Removed(downloads.Ledger.RemoveProfile(ProfileId), changes);

    /// Deleting a profile's data cancels and clears each of its downloads on
    /// its engine.
    internal override void Before(EngineDownloads engineDownloads, CoreTurn turn) {
        foreach (var download in engineDownloads.TrackedDownloads.Where(download => download.ProfileId == ProfileId)) {
            if (download.IsLive) turn.Issue(download.Engine, new CancelEngineDownload(download.ProfileId, download.EngineId));
            turn.Issue(download.Engine, new RemoveEngineDownload(download.ProfileId, download.EngineId));
            engineDownloads.End(download, turn.Changes);
        }
    }

    #endregion
}
