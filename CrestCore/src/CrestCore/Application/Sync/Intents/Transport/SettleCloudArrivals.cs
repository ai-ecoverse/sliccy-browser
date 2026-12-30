using CrestCore.Application;

namespace CrestCore.Contracts;

/// Has the session take the records that wait, because a download ended or an
/// upload is about to compare with them; see `TakeCloudArrivals`. Answers the
/// state alone when none wait.
public sealed record SettleCloudArrivals : CloudTransportIntent {
    #region Actions - Sync

    internal override IReadOnlyList<Change> Apply(CloudTransportStore transport, Func<bool> journalHoldsUploads) =>
        transport.SettlingArrivals();

    #endregion
}
