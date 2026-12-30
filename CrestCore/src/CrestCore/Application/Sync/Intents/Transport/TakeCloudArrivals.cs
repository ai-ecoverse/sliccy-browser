using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Records` arrived from iCloud, with the server fields of `Fields`, which may
/// name records this build cannot read. They join the ones that wait, and the
/// session takes them together, as `MergeSyncRecords` does, once enough time
/// passed; `SettleCloudArrivals` has it take them now. Until then neither the
/// fields nor an engine state saved since reach the device store, so a launch
/// that ends first fetches them again.
///
/// While this device's copy overwrites the cloud's the records are dropped and
/// only their fields kept, and while an account decision waits both are.
/// Answers `CloudArrivalsTaken` when the session took what waited. A merge that
/// fails throws its rejection and leaves a full pull required.
[MessageLimit(MessageLimitAttribute.SessionBytes)]
public sealed record TakeCloudArrivals(IReadOnlyList<SyncRecord> Records, IReadOnlyList<CloudRecordFields> Fields)
    : CloudTransportIntent {
    #region Actions - Sync

    internal override IReadOnlyList<Change> Apply(CloudTransportStore transport, Func<bool> journalHoldsUploads) =>
        transport.Arriving(Records, Fields);

    #endregion
}
