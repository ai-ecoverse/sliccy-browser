using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.StorageFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

/// A device whose file holds a session and its journal, opened as a launch
/// opens it, which takes cloud records through its core as the transport
/// does.
internal sealed class SyncingDevice : IDisposable {
    #region Variables

    private readonly StorageDirectory directory = new();
    private readonly StoredSync stored;

    /// The session the device holds, in the stored format.
    public JsonObject Session => StoredSessionCodec.Encode(stored.Session.Current);

    /// The journal the device's core accepted last.
    public JournalUnderTest Journal => new(stored.Sync.Snapshot);

    #endregion

    #region Constructors

    /// A device whose file holds `session` and `journal`.
    public SyncingDevice(JsonObject session, JournalUnderTest journal) =>
        stored = StoredSyncing(directory, new JsonObject { ["session"] = Canonical(session) }, journal: journal.Document);

    /// A device whose file holds `session`, which its journal from `device`
    /// staged `at` seconds after 1970.
    public SyncingDevice(JsonObject session, Guid device, double at = 100) : this(session, Staged(session, device, at)) { }

    #endregion

    #region Actions - Cloud records

    /// Merges `records` from the cloud and answers the session the device
    /// holds then.
    public JsonObject Merge(IEnumerable<JsonObject> records) {
        stored.App.Send(new MergeSyncRecords([.. records.Select(Cloud)]));
        stored.App.Drain();
        return Session;
    }

    public JsonObject Merge(params JsonObject[] records) => Merge(records.AsEnumerable());

    /// Replaces the session with what the cloud holds and answers the
    /// session the device holds then.
    public JsonObject Replace(IEnumerable<JsonObject> records) {
        stored.App.Send(new ReplaceWithCloudRecords([.. records.Select(Cloud)]));
        stored.App.Drain();
        return Session;
    }

    /// Rebases the journal above what the cloud holds.
    public void Overwrite(IEnumerable<JsonObject> records) {
        stored.App.Send(new OverwriteCloud([.. records.Select(Cloud)]));
        stored.App.Drain();
    }

    /// The journal the device's file holds now.
    public JsonObject StoredJournal => JsonNode.Parse(StoredParts(directory.File)["journal"])!.AsObject();

    /// The session the device's file holds now.
    public JsonObject StoredSession => JsonNode.Parse(StoredParts(directory.File)["core"])!.AsObject();

    /// Sends `intent`, made for the device's workspace, as the person's
    /// edit, without waiting for a stage it queues.
    public void Send(Func<Guid, Intent> intent) {
        stored.App.Send(intent(stored.Workspace));
        stored.App.Drain();
    }

    /// Sends `intent`, made for the device's workspace, as the person's
    /// edit, and stages it as a pause in editing does.
    public void Edit(Func<Guid, Intent> intent) {
        stored.App.Send(intent(stored.Workspace));
        stored.App.Drain();
        stored.Sync.Flush();
        stored.App.Drain();
    }

    /// A window on the device's workspace showing `tab` in `space`.
    public Guid Open(Guid space, Guid tab) {
        var window = Guid.NewGuid();
        stored.App.Send(new OpenWindow(window, stored.Workspace, Saved: false, CopyingWindowId: null, ShowingSpaceId: space,
            [new ShownTab(space, tab)], RestoresTabs: true));
        stored.App.Drain();
        return window;
    }

    /// The cloud saved every record that waits to upload, at the version
    /// the journal holds it at.
    public void MarkUploaded() {
        var journal = Journal;
        stored.App.Send(new AcknowledgeUploads([.. journal.Pending.Select(name =>
            new UploadedRecord(Reference(name), SyncVersionOf(journal.Version(name))))]));
        stored.App.Drain();
    }

    public void Dispose() {
        stored.Dispose();
        directory.Dispose();
    }

    private static JournalUnderTest Staged(JsonObject session, Guid device, double at) {
        var journal = new JournalUnderTest(device);
        journal.Stage(session, at: at);
        return journal;
    }

    #endregion
}
