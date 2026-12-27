using CrestCore.Application;

namespace CrestCore.Contracts;

/// A live download was canceled.
public sealed record CancelDownload(Guid DownloadId, string Message) : DownloadIntent {
    #region Actions - Downloads

    /// A waiting download question can be canceled only from its window on
    /// platforms that require an owning window.
    internal override void Guard(EngineDownloads engineDownloads, Guid? windowId) =>
        engineDownloads.RequireCancellationOwner(DownloadId, windowId);

    internal override void Apply(Downloads downloads, ChangeFeed changes) =>
        downloads.Updated(downloads.Ledger.Cancel(DownloadId, Message), changes);

    /// A download its engine runs is cancelled there.
    internal override void Before(EngineDownloads engineDownloads, CoreTurn turn) {
        if (engineDownloads.Tracking(DownloadId) is not { IsLive: true, IsBlocked: false } download) return;
        engineDownloads.Cancel(download, turn);
        engineDownloads.End(download, turn.Changes);
    }

    #endregion
}
