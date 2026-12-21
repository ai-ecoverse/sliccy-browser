using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// What a journal's `records`, by name, say of current-tab cleanup. Every
/// device cleans up by what it knows, and one that was away knows neither the
/// tabs the others used meanwhile nor a cleanup the person chose since, so a
/// cleanup closes a tab elsewhere only where its Space would have made it.
internal sealed class SyncTabCleanups(IReadOnlyDictionary<string, JsonObject> records) {
    #region Static Variables

    /// How many deletions that did not say why a tab this device took back out
    /// of the archive outlives. Earlier builds may repeat a cleanup they pass
    /// on, until they hear that the tab left the archive.
    public const int MaximumOutlived = 3;

    /// How long before a device hears of a cleanup choice an earlier build made,
    /// and so did not date, it counts as made.
    private static readonly TimeSpan UndatedChoiceAge = TimeSpan.FromDays(1);

    #endregion

    #region Variables

    /// The cleanup each Space chose, read once as its tabs need it.
    private readonly Dictionary<Guid, CurrentTabCleanup> choices = [];

    #endregion

    #region Actions - Lifetime

    /// Until when the Space of `tab`, a tab's live record, keeps it open rather
    /// than as `archive`, its archived value when it has one, in seconds since
    /// 2001: for good while it is pinned or saved, since cleanup takes neither.
    public double KeptUntil(SyncJournalRecord tab, JsonObject? archive) {
        var value = SyncPayload.ValueOf(tab.Payload!);
        return Section(value, archive).IsDurable ? double.PositiveInfinity
            : Choice(tab.SpaceId).KeepsUntil(SyncPayloadType.Tab.ActivatedAt(value)!.Value);
    }

    /// The section `tab`, a tab's live value, sits in by the later move of it
    /// and of `archive`, its archived value when it has one: a tab pinned here
    /// may have left the pinned tabs on the device that archived it.
    public static TabPlacement Section(JsonObject tab, JsonObject? archive) {
        const string moved = StoredSessionCodec.Key.PositionModifiedAt;
        return NativeSyncEvaluator.Placement(archive?[StoredSessionCodec.Key.Tab] is JsonObject archived
            && SyncRecordStamp.Later(NativeSyncEvaluator.Date(tab, moved), NativeSyncEvaluator.Date(archived, moved)) == 1 ? archived : tab);
    }

    /// The cleanup `space` chose, or the one a Space starts with while its
    /// record has not arrived.
    private CurrentTabCleanup Choice(Guid space) => choices.TryGetValue(space, out var known) ? known
        : choices[space] = StoredSessionCodec.DecodeCurrentTabCleanup(Live(SyncRecordKind.Space, space)?[StoredSessionCodec.Key.BrowsingPreferences]);

    /// When `space` chose its cleanup, heard of by `now`, both in seconds since
    /// 2001.
    private double ChosenAt(Guid space, double now) =>
        (Live(SyncRecordKind.Space, space) is { } value ? NativeSyncEvaluator.Date(value, SyncPayload.Key.CurrentTabCleanupModifiedAt) : null)
            ?? now - UndatedChoiceAge.TotalSeconds;

    #endregion

    #region Actions - Conflicts

    /// Whichever of `first` and `second`, two copies of one record, is an open
    /// tab that the other says a cleanup deleted while its Space still kept it,
    /// or null when that does not decide between them. `device` is the one
    /// whose journal holds the records, the tab's archive record merged.
    public JsonObject? KeptOpen(JsonObject first, JsonObject second, Guid device) {
        var (tab, deleted) = new SyncJournalRecord(first).IsTombstone
            ? (new SyncJournalRecord(second), new SyncJournalRecord(first)) : (new SyncJournalRecord(first), new SyncJournalRecord(second));
        if (tab.KindName != SyncRecordKind.Tab.Name || tab.IsTombstone || !deleted.IsTombstone) return null;
        var archive = Archived(tab.Id);
        return CleanedUpAt(deleted, archive, device) is { } cleaned && KeptUntil(tab, archive) >= cleaned ? tab.Json : null;
    }

    /// Whether `deletion`, a cleanup's of the tab `before` held open, went
    /// against its Space: the Space had already chosen a cleanup that keeps the
    /// tab, and the device that cleaned up had not heard. One made before the
    /// Space chose stands. `now` is in seconds since 2001.
    public bool Overrules(SyncJournalRecord deletion, SyncJournalRecord before, Guid device, double now) {
        var archive = Archived(deletion.Id);
        return deletion.SpaceId == before.SpaceId && (DeletedFor(deletion).IsCleanup || ConfirmsCleanup(deletion))
            && CleanedUpAt(deletion, archive, device) is { } cleaned
            && KeptUntil(before, archive) >= cleaned
            && Math.Min(cleaned, NativeSyncEvaluator.Date(deletion.Tombstone!, SyncJournalRecord.Key.DeletedAt)!.Value) >= ChosenAt(deletion.SpaceId, now);
    }

    /// Whether `arrived`, an archived copy of the tab a cleanup archived here as
    /// `held`, is the person's close of it, which the device that cleaned up had
    /// not heard of: the close stands, unless the tab was opened again since.
    public static bool Outranks(SyncJournalRecord arrived, SyncJournalRecord held) {
        if (held.KindName != SyncRecordKind.Archive.Name || held.IsTombstone || arrived.IsTombstone) return false;
        var (close, cleanup) = (SyncPayload.ValueOf(arrived.Payload!), SyncPayload.ValueOf(held.Payload!));
        var tab = cleanup[StoredSessionCodec.Key.Tab]!.AsObject();
        var closed = NativeSyncEvaluator.Date(close, StoredSessionCodec.Key.ArchivedAt);
        return NativeSyncEvaluator.ArchivedFor(cleanup).IsCleanup && !NativeSyncEvaluator.ArchivedFor(close).IsCleanup
            && SyncPayloadType.Tab.ActivatedAt(tab) <= closed && !(NativeSyncEvaluator.Date(tab, StoredSessionCodec.Key.PositionModifiedAt) > closed);
    }

    /// Whether `deleted` is the deletion of a tab whose archive record, which
    /// says whether a person or a cleanup closed it, has not arrived.
    public bool AwaitsArchive(SyncJournalRecord deleted) => deleted.KindName == SyncRecordKind.Tab.Name && deleted.IsTombstone
        && !DeletedFor(deleted).IsExplicit && Archived(deleted.Id) is null;

    /// The archive confirms this deletion came from a cleanup, even when
    /// an earlier build passed it on as a close. A deletion that predates
    /// the archive belongs to an earlier event.
    public bool ConfirmsCleanup(SyncJournalRecord deleted) =>
        deleted.KindName == SyncRecordKind.Tab.Name && deleted.IsTombstone && !DeletedFor(deleted).IsExplicit
        && Archived(deleted.Id) is { } archive && NativeSyncEvaluator.ArchivedFor(archive).IsCleanup
        && SyncJson.Identity(archive[StoredSessionCodec.Key.Tab]![StoredSessionCodec.Key.SpaceId]) == deleted.SpaceId
        && NativeSyncEvaluator.Date(archive, StoredSessionCodec.Key.ArchivedAt)
            <= NativeSyncEvaluator.Date(deleted.Tombstone!, SyncJournalRecord.Key.DeletedAt);

    /// When a cleanup deleted the tab `deleted`, its tombstone, stands for, in
    /// seconds since 2001, or null when a person did or nothing here says yet.
    ///
    /// `archive`, the tab's archived value, tells more than the tombstone:
    /// earlier builds pass a cleanup they received on as an ordinary close, and
    /// a device that merges long after it cleaned up dates the tombstone by the
    /// merge. Once this device has taken the tab back out of the archive, a
    /// deletion that brings no archive record of its own is most likely that
    /// same cleanup, however late it arrives, and closing the tab for it would
    /// leave it in neither place.
    ///
    /// A person's close brings no archive record either when the tab showed a
    /// page that never syncs. Nothing tells the two apart but that the device it
    /// was closed on deletes the tab again each time it comes back, so the tab
    /// closes after `MaximumOutlived` of them.
    private double? CleanedUpAt(SyncJournalRecord deleted, JsonObject? archive, Guid device) {
        var reason = DeletedFor(deleted);
        if (reason.IsExplicit) return null;
        if (archive is not null)
            return NativeSyncEvaluator.ArchivedFor(archive).IsCleanup ? NativeSyncEvaluator.Date(archive, StoredSessionCodec.Key.ArchivedAt) : null;
        if (records.TryGetValue(SyncRecordKind.Archive.RecordName(deleted.Id), out var json) && new SyncJournalRecord(json) is var gone) {
            var left = DeletedFor(gone);
            if (left.IsExplicit) return null;
            if (gone.Version.DeviceId == device && !left.IsCleanup && gone.Outlived < MaximumOutlived) return double.NegativeInfinity;
        }
        return reason.IsCleanup ? NativeSyncEvaluator.Date(deleted.Tombstone!, SyncJournalRecord.Key.DeletedAt) : null;
    }

    /// The value the archive record of the tab `id` holds, or null when it has
    /// not arrived or is gone.
    private JsonObject? Archived(Guid id) => Live(SyncRecordKind.Archive, id);

    /// The value the record of `kind` with identity `id` holds, or null when it
    /// has not arrived or is gone.
    private JsonObject? Live(SyncRecordKind kind, Guid id) => records.TryGetValue(kind.RecordName(id), out var json)
        && new SyncJournalRecord(json).Payload is { } payload ? SyncPayload.ValueOf(payload) : null;

    private static SyncDeletionReason DeletedFor(SyncJournalRecord deleted) =>
        SyncDeletionReason.Named(deleted.Tombstone![SyncJournalRecord.Key.Reason]!.GetValue<string>())!;

    #endregion
}
