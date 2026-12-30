using CrestCore.Application;

namespace CrestCore.Contracts;

/// Keeps the sync engine's saved state, which it hands the transport to
/// resume from. While records that arrived wait for the session, it waits
/// with them; see `TakeCloudArrivals`.
public sealed record SaveCloudEngineState(byte[] Serialization) : CloudTransportIntent {
    #region Actions - Sync

    internal override IReadOnlyList<Change> Apply(CloudTransportStore transport, Func<bool> journalHoldsUploads) =>
        transport.Changing(() => transport.KeepEngineState(Serialization));

    #endregion
}
