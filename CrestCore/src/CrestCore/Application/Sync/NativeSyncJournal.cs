using System.Buffers;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Immutable sync state. Copies share records until a semantic transition
/// replaces them; failed transitions never publish clocks, records or pending IDs.
public sealed partial class NativeSyncJournal {
    #region Types

    /// The journal's own members and the record categories its preferences
    /// name, as the stored journal spells them.
    internal static class Key {
        public const string SchemaVersion = "schemaVersion";
        public const string Preferences = "preferences";
        public const string Records = "records";
        public const string PendingRecordIds = "pendingRecordIDs";
        public const string SavedStructure = "savedStructure";
        public const string CurrentTabs = "currentTabs";
        public const string HistoryAndArchive = "historyAndArchive";
        public const string ExtensionSettings = "extensionSettings";
    }

    #endregion

    #region Static Variables

    public const int MaximumBytes = MessageLimitAttribute.SessionBytes;
    public const int MaximumRecords = 250_000;
    /// How long a tab's record stays beside its deletion, for an archive record
    /// or a choice of its Space's that may never come.
    internal static readonly TimeSpan KeepsBeforeDeletion = TimeSpan.FromDays(30);
    private static readonly ConditionalWeakTable<JsonObject, byte[]> EncodedRecords = new();
    private static readonly HashSet<string> EmptyRecordNames = new(StringComparer.Ordinal);

    #endregion

    #region Variables

    private readonly JsonObject metadata;
    private readonly Dictionary<string, JsonObject> records;
    private readonly HashSet<string> pending;
    private readonly StagedHistorySnapshot? stagedHistory;
    internal IEnumerable<JsonObject> Records => records.Values;
    internal JsonNode Preferences => metadata[Key.Preferences]!.DeepClone();
    /// How many records wait to upload.
    internal int PendingCount => pending.Count;
    /// How many records the journal holds, tombstones included.
    internal int RecordCount => records.Count;

    #endregion

    #region Constructors

    public NativeSyncJournal(ReadOnlySpan<byte> bytes) : this(Parse(bytes)) { }

    /// The journal `source`, a stored journal parsed once, which it takes
    /// over: nothing else may hold it.
    internal NativeSyncJournal(JsonObject source) {
        if (SyncJson.Int(source[Key.SchemaVersion]!) != 1) throw new BrowserRuleException(BrowserRule.VersionMismatch);
        // Every member but the records, which the journal keeps by name.
        metadata = new JsonObject(source.Where(member => member.Key is not (Key.Records or Key.PendingRecordIds))
            .Select(member => KeyValuePair.Create(member.Key, member.Value?.DeepClone())));
        _ = Id(metadata[SyncJournalRecord.Key.DeviceId]);
        records = RecordMap(source[Key.Records]!.AsArray());
        pending = source[Key.PendingRecordIds]!.AsArray().Select(n => SyncJournalRecord.NameOf(n!)).ToHashSet(StringComparer.Ordinal);
        if (!pending.IsSubsetOf(records.Keys)) throw new BrowserRuleException(BrowserRule.InvalidSyncPending);
        ulong clock = SyncJson.ULong(metadata[SyncJournalRecord.Key.LogicalClock]!);
        foreach (var record in records.Values) clock = Math.Max(clock, new SyncJournalRecord(record).Clock);
        metadata[SyncJournalRecord.Key.LogicalClock] = clock;
    }

    private NativeSyncJournal(JsonObject metadata, Dictionary<string, JsonObject> records, HashSet<string> pending,
        StagedHistorySnapshot? stagedHistory = null) {
        this.metadata = metadata;
        this.records = records;
        this.pending = pending;
        this.stagedHistory = stagedHistory;
    }

    /// The journal of a device that has staged nothing yet: no records, the
    /// clock at zero, and every record category synced.
    public static NativeSyncJournal Fresh(Guid deviceId) => new(Encoding.UTF8.GetBytes(new JsonObject {
        [Key.SchemaVersion] = 1,
        [SyncJournalRecord.Key.DeviceId] = deviceId.ToString("D").ToUpperInvariant(),
        [SyncJournalRecord.Key.LogicalClock] = 0,
        [Key.Preferences] = new JsonObject {
            [Key.SavedStructure] = true,
            [Key.CurrentTabs] = true,
            [Key.HistoryAndArchive] = true,
            [Key.ExtensionSettings] = true
        },
        [Key.Records] = new JsonArray(),
        [Key.PendingRecordIds] = new JsonArray()
    }.ToJsonString()));

    #endregion

    #region Actions - Decoding

    private static JsonObject Parse(ReadOnlySpan<byte> bytes) {
        if (bytes.Length is 0 or > MaximumBytes) throw new BrowserRuleException(BrowserRule.SyncSizeLimit);
        return JsonNode.Parse(bytes, documentOptions: JsonDepth.Session.Options)!.AsObject();
    }

    private static Guid Id(JsonNode? node) => SyncJson.Identity(node);

    private static JsonNode PayloadSpace(JsonObject payload) =>
        SyncPayloadType.Of(payload).SpaceIdentity(SyncPayload.ValueOf(payload));

    #endregion

    #region Actions - Upgrading

    /// `session`, which a build that held the synced fields of `version` saved
    /// (see `StoredSessionCodec.SyncedFieldsVersion`), with what the live
    /// records hold of the fields added since: that session could not keep
    /// them, and this journal did. `session` itself when it is that version or
    /// newer. A record no client reads gives nothing.
    internal SessionState Adopting(SessionState session, int version) {
        if (version >= StoredSessionCodec.SyncedFieldsVersion) return session;
        foreach (var json in records.Values) {
            if (new SyncJournalRecord(json) is not { Payload: { } payload } record
                || SyncPayloadType.Named(record.KindName) is not { } type
                || !type.HoldsAdded(SyncPayload.ValueOf(payload), version)) continue;
            try {
                session = SyncPayload.Decode(payload, SyncPayloadForm.Journal).Adopted(session, version);
            } catch (UnreadableSyncPayloadException) {
            }
        }
        return session;
    }

    #endregion

    #region Actions - Journal updates

    /// The journal of a restored checkpoint, owned by a new device identity so
    /// it never reissues a version it issued after the checkpoint was taken.
    /// Its records, clock and pending uploads are unchanged.
    public NativeSyncJournal Recovered(Guid deviceId) {
        if (deviceId == Id(metadata[SyncJournalRecord.Key.DeviceId])) throw new ArgumentException("A recovered journal takes a new device identity.", nameof(deviceId));
        var fields = metadata.DeepClone().AsObject();
        fields[SyncJournalRecord.Key.DeviceId] = deviceId.ToString("D").ToUpperInvariant();
        return new(fields, new(records, StringComparer.Ordinal), new(pending, StringComparer.Ordinal));
    }

    /// The Space the record `name` names belongs to here, or null when the
    /// journal holds no such record.
    internal Guid? SpaceOf(string name) => records.TryGetValue(name, out var record) ? new SyncJournalRecord(record).SpaceId : null;

    /// The journal after staging `session`, a typed session whose unchanged
    /// per-Space history lists reuse the history records already staged when
    /// sync preferences and Space cleanup allow it. Records it no longer holds
    /// are deleted, where their absence authorizes a deletion, for the reason
    /// `removals` names for them by record name, else for `reason`, but a folder
    /// `emptied` names is marked emptied instead; `now` in seconds since 2001
    /// dates the tombstones and the marks.
    internal NativeSyncJournal Stage(SessionState session, SyncDeletionReason reason, double now,
        IReadOnlyDictionary<string, SyncDeletionReason>? removals = null, IReadOnlySet<string>? emptied = null) {
        var preferences = metadata[Key.Preferences]!;
        var policy = NativeSyncProjection.Preferences(preferences);
        var cleaning = session.DeletingSpaceIds;
        var seenSpaces = new HashSet<Guid>();
        bool duplicateSpaces = false;
        foreach (var space in session.Spaces)
            if (!seenSpaces.Add(space.Id)) { duplicateSpaces = true; break; }
        HashSet<Guid>? reusedSpaces = null;
        HashSet<string>? preservedHistory = null;
        if (!duplicateSpaces && stagedHistory is { } prior && prior.SyncedHistoryAndArchive == policy.HistoryAndArchive) {
            foreach (var space in session.Spaces) {
                if (cleaning.Contains(space.Id)) continue;
                if (!prior.Spaces.TryGetValue(space.Id, out var cached) || !ReferenceEquals(cached.Entries, space.History)) continue;
                reusedSpaces ??= [];
                reusedSpaces.Add(space.Id);
                if (cached.RecordNames.Count > 0) {
                    preservedHistory ??= new(StringComparer.Ordinal);
                    preservedHistory.UnionWith(cached.RecordNames);
                }
            }
        }
        var projectedSession = !policy.HistoryAndArchive || reusedSpaces is { Count: > 0 }
            ? session with {
                Spaces = [.. session.Spaces.Select(space =>
                    !policy.HistoryAndArchive || reusedSpaces?.Contains(space.Id) == true
                        ? space with { History = [] }
                        : space)]
            }
            : session;
        var encodedSession = StoredSessionCodec.Encode(projectedSession);
        var archiveReasons = ArchiveReasons(encodedSession);
        var payloads = NativeSyncProjection.Project(encodedSession, preferences, records.Values);
        var result = Stage(payloads, archiveReasons, cleaning, reason, now, removals, emptied, preservedHistory, out var desired);
        if (duplicateSpaces) return result;
        var nextSpaces = new Dictionary<Guid, (IReadOnlyList<HistoryEntryState> Entries, HashSet<string> RecordNames)>();
        Dictionary<Guid, HashSet<string>>? projectedHistory = null;
        if (policy.HistoryAndArchive) {
            foreach (var (name, payload) in desired) {
                if (SyncPayloadType.Of(payload) != SyncPayloadType.History) continue;
                var spaceId = Id(PayloadSpace(payload));
                projectedHistory ??= [];
                if (!projectedHistory.TryGetValue(spaceId, out var names)) {
                    names = new(StringComparer.Ordinal);
                    projectedHistory[spaceId] = names;
                }
                names.Add(name);
            }
        }
        foreach (var space in session.Spaces) {
            if (cleaning.Contains(space.Id)) continue;
            if (reusedSpaces?.Contains(space.Id) == true) nextSpaces[space.Id] = stagedHistory!.Spaces[space.Id];
            else if (!policy.HistoryAndArchive) nextSpaces[space.Id] = (space.History, EmptyRecordNames);
            else nextSpaces[space.Id] = (space.History, projectedHistory?.GetValueOrDefault(space.Id) ?? EmptyRecordNames);
        }
        return result.WithStagedHistory(new(policy.HistoryAndArchive, nextSpaces));
    }

    /// Why each tab `session` archived was archived, by its identity. One
    /// another device archived keeps the cause its record carries, so a cleanup
    /// stays a cleanup on every device it reaches.
    private Dictionary<Guid, ArchiveReason> ArchiveReasons(JsonObject session) =>
        NativeSyncProjection.Items(session, StoredSessionCodec.Key.Spaces)
            .SelectMany(space => NativeSyncProjection.Items(space!, StoredSessionCodec.Key.ArchivedTabs))
            .Select(archived => (Id: Id(archived![StoredSessionCodec.Key.Tab]![StoredSessionCodec.Key.Id]),
                Reason: ArchiveReason.Known(NativeSyncProjection.ArchiveReasonName(archived!))))
            .ToDictionary(archived => archived.Id, archived => archived.Reason.IsReceived
                && records.GetValueOrDefault(SyncRecordKind.Archive.RecordName(archived.Id)) is { } shared
                && new SyncJournalRecord(shared).Payload is { } payload
                    ? ArchiveReason.Known(archived.Reason.SyncProjection(NativeSyncEvaluator.ArchivedFor(SyncPayload.ValueOf(payload)).Name)) : archived.Reason);

    /// The journal after staging `payloads`, everything a session holds that
    /// syncs, as `Stage(session:)` does: `archiveReasons` says why each archived
    /// tab was archived, and a record of a Space in `cleaning`, whose deletion
    /// is under way on this device, is left as it is, as is one
    /// `preservedHistory` names, which `payloads` leaves out. `desired` answers
    /// what `payloads` stage by record name.
    ///
    /// A folder an edit emptied keeps its record, marked emptied, so a device
    /// that still holds a tab in it keeps it. Since a device leaves a group or
    /// a marked folder out of its session while it holds nothing, absence alone
    /// never deletes one: only an edit that removed it does.
    internal NativeSyncJournal Stage(JsonArray payloads, IReadOnlyDictionary<Guid, ArchiveReason> archiveReasons,
        IReadOnlySet<Guid> cleaning, SyncDeletionReason reason, double now, IReadOnlyDictionary<string, SyncDeletionReason>? removals,
        IReadOnlySet<string>? emptied, HashSet<string>? preservedHistory, out Dictionary<string, JsonObject> desired) {
        var preferences = metadata[Key.Preferences]!;
        var draft = new Draft(this);
        desired = draft.Desired(payloads, cleaning, preservedHistory);
        CarryMarks(desired, draft.Records, preferences, now);
        DateCleanups(desired, draft.Records, now);
        foreach (var (name, payload) in desired.OrderBy(p => p.Key, StringComparer.Ordinal)) {
            if (draft.Records.TryGetValue(name, out var existing)
                && NativeSyncEvaluator.Equivalent(new SyncJournalRecord(existing).Payload, payload)) continue;
            draft.Records[name] = draft.Save(payload);
            draft.Pending.Add(name);
        }
        // Parent evidence is from the accepted journal before staging, built
        // only when a record is missing from `desired` and needs deletion checks.
        HashSet<Guid>? spaces = null;
        Dictionary<Guid, SyncJournalRecord>? folders = null;
        foreach (var (name, json) in draft.Records.ToArray()) {
            if (desired.ContainsKey(name) || preservedHistory?.Contains(name) == true) continue;
            var record = new SyncJournalRecord(json);
            if (cleaning.Contains(record.SpaceId)) continue;
            if (record.Payload is not { } payload) {
                if (now - record.KeptAt > KeepsBeforeDeletion.TotalSeconds) draft.Records[name] = record.KeepingNone();
                continue;
            }
            var type = SyncPayloadType.Of(payload);
            var value = SyncPayload.ValueOf(payload);
            if (!type.SyncsUnder(preferences, value)) continue;
            SyncDeletionReason? deletion;
            if (!type.IsPortable(value)) deletion = SyncDeletionReason.Superseded;
            else {
                if (spaces is null) {
                    var accepted = records.Values.Select(r => new SyncJournalRecord(r)).ToArray();
                    spaces = accepted.Where(r => r.KindName == SyncRecordKind.Space.Name).Select(r => r.SpaceId).ToHashSet();
                    folders = accepted.Where(r => r.KindName == SyncRecordKind.Folder.Name).ToDictionary(r => r.Id);
                }
                if (!spaces.Contains(record.SpaceId) || !AncestryArrived(type.ParentFolder(value), folders!)) continue;
                var spaceStays = desired.ContainsKey(SyncRecordKind.Space.RecordName(record.SpaceId));
                var removal = removals?.GetValueOrDefault(name);
                if (spaceStays && emptied?.Contains(name) == true && type.Emptied(payload, now) is { } marked) {
                    if (NativeSyncEvaluator.Equivalent(payload, marked)) continue;
                    draft.Records[name] = draft.Save(marked);
                    draft.Pending.Add(name);
                    continue;
                }
                if (spaceStays && removal is null && type.HidesWhenEmpty(value)) continue;
                deletion = type.DeletionReason(value, archiveReasons.GetValueOrDefault(record.Id), spaceStays, removal ?? reason);
            }
            if (deletion is null) continue;
            draft.Records[name] = draft.Delete(json, deletion, now);
            // This device cleans up by the choice it knows, which the Space may
            // have left already.
            if (type == SyncPayloadType.Tab && deletion.IsCleanup)
                draft.Records[name] = new SyncJournalRecord(draft.Records[name]).Keeping(new(record.KeepingNone()), now);
            // Remember the archive the person just restored, so another
            // device writing it again cannot close the tab a second time.
            if (type == SyncPayloadType.Archive && deletion == SyncDeletionReason.Superseded) {
                string tab = SyncRecordKind.Tab.RecordName(record.Id);
                if (desired.TryGetValue(tab, out var opened) && Id(PayloadSpace(opened)) == record.SpaceId
                    && (!records.TryGetValue(tab, out var prior) || new SyncJournalRecord(prior).IsTombstone))
                    draft.Records[name] = new SyncJournalRecord(draft.Records[name]).Restoring(value, now);
            }
            draft.Pending.Add(name);
        }
        return draft.Finish();
    }

    private NativeSyncJournal WithStagedHistory(StagedHistorySnapshot snapshot) =>
        new(metadata, records, pending, snapshot);

    /// The journal after merging `incoming`, records in the journal's form:
    /// a record it lacks is taken, and one it holds resolves with the local
    /// copy. A resolution that is neither side's waits to upload, and so does a
    /// local tab that outlived a later deletion. A tab this device cleaned up
    /// opens again once its Space arrives having chosen to keep it. `now` in
    /// seconds since 2001 dates what is kept beside a deletion.
    internal NativeSyncJournal Merge(JsonArray incoming, double now) {
        if (incoming.Count == 0) return this;
        var draft = new Draft(this);
        var device = Id(metadata[SyncJournalRecord.Key.DeviceId]);
        var cleanups = new SyncTabCleanups(draft.Records);
        var arrived = draft.Arrive(incoming);
        // A deletion that came ahead of the archive record that says why
        // arrives again with it, for the tab as it stood.
        foreach (var archived in arrived.Values.Select(record => new SyncJournalRecord(record))
            .Where(record => record.KindName == SyncRecordKind.Archive.Name && !record.IsTombstone).ToArray()) {
            string name = SyncRecordKind.Tab.RecordName(archived.Id);
            if (!draft.Records.TryGetValue(name, out var held) || new SyncJournalRecord(held) is not { IsTombstone: true, BeforeDeletion: { } before } deletion
                || !cleanups.AwaitsArchive(deletion)) continue;
            draft.Records[name] = before.Json.DeepClone().AsObject();
            arrived.TryAdd(name, deletion.KeepingNone());
        }
        // What a tab's deletion means depends on its Space's cleanup and on its
        // archive record, so both merge before any tab does.
        foreach (var (name, remote) in arrived.OrderBy(record => new SyncJournalRecord(record.Value).KindName == SyncRecordKind.Tab.Name)) {
            if (!draft.Records.TryGetValue(name, out var local)) {
                draft.Records[name] = remote;
                continue;
            }
            var (last, other) = (new SyncJournalRecord(local), new SyncJournalRecord(remote));
            if (last.RepeatsRestoredArchive(other)) {
                if (other.Version.CompareTo(last.Version) > 0) draft.WriteAgain(name);
                continue;
            }
            bool awaits = cleanups.AwaitsArchive(other);
            bool cleanup = cleanups.ConfirmsCleanup(other);
            if (last is { IsTombstone: true, BeforeDeletion: { } cleaned } && last.KindName == SyncRecordKind.Tab.Name) {
                // Keep edits with the tab. A confirmed cleanup may still be
                // overruled by the Space, but a person's close settles it.
                if (!other.IsTombstone) last = new(last.Keeping(new(NativeSyncEvaluator.Resolve(cleaned.Json, remote)), last.KeptAt ?? now));
                else if (!awaits && other.Version.DeviceId != device) {
                    if (cleanups.Overrules(other, cleaned, device, now)) last = cleaned;
                    else if (!cleanup) last = new(last.KeepingNone());
                }
                local = last.Json;
            }
            var resolved = cleanups.KeptOpen(local, remote, device)
                ?? (SyncTabCleanups.Outranks(other, last.BeforeDeletion ?? last) ? remote : NativeSyncEvaluator.Resolve(local, remote));
            if (last is { IsTombstone: true, BeforeDeletion: { } prior } && last.KindName == SyncRecordKind.Tab.Name
                && !other.IsTombstone && !new SyncJournalRecord(resolved).IsTombstone)
                resolved = NativeSyncEvaluator.MergeFields(prior, other, winner: 1);
            draft.Records[name] = resolved;
            // An acknowledged local winner does not become pending merely
            // because a fetch races an older server version. A tab that outlived
            // a later deletion is written past it, so every device that took the
            // deletion opens the tab again.
            if (NativeSyncEvaluator.Equivalent(resolved, local)) {
                if (!Outlived(last, other)) continue;
                draft.Records[name] = draft.Save(last.Payload!);
                draft.Pending.Add(name);
                string archive = SyncRecordKind.Archive.RecordName(last.Id);
                if (awaits && draft.Records.TryGetValue(archive, out var gone)) draft.Records[archive] = new SyncJournalRecord(gone).Outliving();
            } else if (!NativeSyncEvaluator.Equivalent(resolved, remote)) draft.Pending.Add(name);
            // The Space can arrive after both halves of a cleanup. Keep the
            // tab as we would for a cleanup made here, even across a replay.
            if ((awaits || (cleanup && new SyncJournalRecord(resolved).IsTombstone))
                && (last.BeforeDeletion ?? (last.IsTombstone ? null : last)) is { } kept && kept.SpaceId == other.SpaceId)
                draft.Records[name] = new SyncJournalRecord(draft.Records[name]).Keeping(kept, last.KeptAt ?? now);
        }
        var spaces = arrived.Values.Select(record => new SyncJournalRecord(record))
            .Where(record => record.KindName == SyncRecordKind.Space.Name).Select(record => record.SpaceId).ToHashSet();
        if (spaces.Count == 0) return draft.Finish();
        foreach (var deletion in draft.Records.Values.Select(record => new SyncJournalRecord(record))
            .Where(record => record.IsTombstone && record.KindName == SyncRecordKind.Tab.Name && spaces.Contains(record.SpaceId)).ToArray())
            if (deletion.BeforeDeletion is { } before && cleanups.Overrules(deletion, before, device, now)) draft.TakeBack(deletion, before, now);
        return draft.Finish();
    }

    /// Whether `local`, the copy that won, is live though `remote` deleted it
    /// at a later version.
    private static bool Outlived(SyncJournalRecord local, SyncJournalRecord remote) =>
        !local.IsTombstone && remote.IsTombstone && remote.Version.CompareTo(local.Version) > 0;

    /// The journal that holds exactly `incoming`, records in the journal's
    /// form, with nothing waiting to upload.
    internal NativeSyncJournal Replace(JsonArray incoming) {
        var draft = new Draft(this);
        draft.Records = draft.Arrive(incoming);
        draft.Pending.Clear();
        return draft.Finish();
    }

    /// The journal after rebasing above `cloud`, records the cloud holds, from
    /// `session`: each record is written above the cloud's and waits to upload.
    /// A record the session no longer holds is deleted for the reason `removals`
    /// names for it, else as superseded; `now` in seconds since 2001 dates the
    /// tombstones. A Space's deletion under way on this device is local recovery
    /// state: it neither edits the Space's records nor revives an incoming
    /// deletion of them.
    internal NativeSyncJournal Overwrite(SessionState session, JsonArray cloud, double now,
        IReadOnlyDictionary<string, SyncDeletionReason>? removals = null) {
        var draft = new Draft(this);
        foreach (var (name, remote) in draft.Arrive(cloud)) draft.Records[name] = remote;
        var cleaning = session.DeletingSpaceIds;
        var desired = draft.Desired(NativeSyncProjection.Project(StoredSessionCodec.Encode(session), metadata[Key.Preferences]!, records.Values), cleaning);
        DateCleanups(desired, draft.Records, now);
        draft.Pending.Clear();
        var preferences = metadata[Key.Preferences]!;
        foreach (string name in draft.Records.Keys.Union(desired.Keys).Order(StringComparer.Ordinal).ToArray()) {
            if (draft.Records.TryGetValue(name, out var held) && cleaning.Contains(new SyncJournalRecord(held).SpaceId)) continue;
            if (desired.TryGetValue(name, out var payload)) draft.Records[name] = draft.Save(payload);
            else {
                if (new SyncJournalRecord(draft.Records[name]).Payload is { } old
                    && !SyncPayloadType.Of(old).SyncsUnder(preferences, SyncPayload.ValueOf(old))) continue;
                draft.Records[name] = draft.Delete(draft.Records[name], removals?.GetValueOrDefault(name) ?? SyncDeletionReason.Superseded, now);
            }
            draft.Pending.Add(name);
        }
        return draft.Finish();
    }

    /// Carries each folder's emptied and held dates from the record it
    /// replaces into the copy `desired` writes, since the session keeps
    /// neither. A folder that stands emptied while it holds a tab that syncs is
    /// held again as of `now`, so it shows on every device. One this device
    /// shows only for a tab of its own that never syncs, such as a Start Page,
    /// stays emptied, so every other device goes on leaving it out. `held` are
    /// the records the journal holds; `now` is in seconds since 2001.
    private void CarryMarks(Dictionary<string, JsonObject> desired, IReadOnlyDictionary<string, JsonObject> held, JsonNode preferences,
        double now) {
        // Only the dates are read, so a record an earlier build stored, which
        // the strict reader may refuse, never stops a stage.
        static (double? Emptied, double? Held) Dates(JsonObject? record) {
            if (record is null || new SyncJournalRecord(record).Payload is not { } payload || SyncPayloadType.Of(payload) != SyncPayloadType.Folder)
                return (null, null);
            var value = SyncPayload.ValueOf(payload);
            return (NativeSyncEvaluator.Date(value, SyncPayload.Key.EmptiedAt), NativeSyncEvaluator.Date(value, SyncPayload.Key.HeldAt));
        }
        var dated = desired.Where(item => SyncPayloadType.Of(item.Value) == SyncPayloadType.Folder)
            .Select(item => (Name: item.Key, Dates: Dates(held.GetValueOrDefault(item.Key))))
            .Where(item => item.Dates is not (null, null)).ToArray();
        if (dated.Length == 0) return;
        var parents = desired.Values.Where(payload => SyncPayloadType.Of(payload) == SyncPayloadType.Folder).Select(SyncPayload.ValueOf)
            .ToDictionary(value => Id(value[StoredSessionCodec.Key.Id]), value => SyncPayloadType.Folder.ParentFolder(value) is { } parent ? Id(parent) : (Guid?)null);
        HashSet<Guid> holding = [];
        foreach (var payload in desired.Values) {
            var (type, value) = (SyncPayloadType.Of(payload), SyncPayload.ValueOf(payload));
            if (type != SyncPayloadType.Tab || !type.IsPortable(value) || !type.SyncsUnder(preferences, value)) continue;
            for (var next = type.ParentFolder(value) is { } folder ? Id(folder) : (Guid?)null; next is { } id && holding.Add(id);
                next = parents.GetValueOrDefault(id)) { }
        }
        foreach (var (name, (emptied, heldAt)) in dated) {
            var carried = desired[name].DeepClone().AsObject();
            var value = SyncPayload.ValueOf(carried);
            var lastHeld = heldAt;
            if (FolderPayload.StandsEmptied(emptied, heldAt) && holding.Contains(Id(value[StoredSessionCodec.Key.Id])))
                lastHeld = Math.Max(now, emptied!.Value + 0.001);
            if (emptied is { } went) value[SyncPayload.Key.EmptiedAt] = went;
            if (lastHeld is { } kept) value[SyncPayload.Key.HeldAt] = kept;
            desired[name] = carried;
        }
    }

    /// Dates when each Space `desired` writes last chose when it cleans up its
    /// open tabs, which the session does not keep: as of `now` where the record
    /// it replaces, among `held`, chose otherwise, else as that record says;
    /// `now` is in seconds since 2001.
    private static void DateCleanups(Dictionary<string, JsonObject> desired, IReadOnlyDictionary<string, JsonObject> held, double now) {
        const string chosenAt = SyncPayload.Key.CurrentTabCleanupModifiedAt;
        static CurrentTabCleanup Choice(JsonObject space) => StoredSessionCodec.DecodeCurrentTabCleanup(space[StoredSessionCodec.Key.BrowsingPreferences]);
        foreach (var (name, payload) in desired.Where(item => SyncPayloadType.Of(item.Value) == SyncPayloadType.Space).ToArray()) {
            if (!held.TryGetValue(name, out var record) || new SyncJournalRecord(record).Payload is not { } replaced) continue;
            var before = SyncPayload.ValueOf(replaced);
            var date = NativeSyncEvaluator.Date(before, chosenAt);
            if (Choice(SyncPayload.ValueOf(payload)) != Choice(before)) date = Math.Max(now, (date ?? double.MinValue) + 0.001);
            if (date is null) continue;
            var dated = payload.DeepClone().AsObject();
            SyncPayload.ValueOf(dated)[chosenAt] = date;
            desired[name] = dated;
        }
    }

    /// Whether every folder above `parent`, the folder a record sits in, is
    /// one of `folders` and holds a folder, so its absence is evidence.
    private static bool AncestryArrived(JsonNode? parent, Dictionary<Guid, SyncJournalRecord> folders) {
        var next = parent;
        var seen = new HashSet<Guid>();
        while (next is not null) {
            var id = Id(next);
            if (!folders.TryGetValue(id, out var record)) return false;
            if (!seen.Add(id)) return true; // Materialization rejects cycles.
            if (record.Payload is not { } folder) return false;
            next = SyncPayload.ValueOf(folder)[StoredSessionCodec.Key.ParentId];
        }
        return true;
    }

    #endregion

    #region Actions - Uploads

    /// The records that wait to upload, in the order of their names.
    internal IReadOnlyList<SyncRecordReference> PendingReferences() =>
        [.. pending.Order(StringComparer.Ordinal).Select(name => new SyncJournalRecord(records[name]).Reference)];

    /// Whether the journal holds the record `reference` names.
    internal bool Holds(SyncRecordReference reference) => records.ContainsKey(reference.Kind.RecordName(reference.Id));

    /// The record `reference` names as the cloud transport uploads it, its
    /// body in the CloudKit form at the schema it needs, or null when the
    /// journal holds no such record or holds one this device does not send:
    /// one no client reads, or one naming an address it cannot spell as every
    /// client parses it.
    internal SyncRecord? Uploading(SyncRecordReference reference) {
        if (!records.TryGetValue(reference.Kind.RecordName(reference.Id), out var json)) return null;
        var record = new SyncJournalRecord(json);
        try {
            var body = SyncRecordBody.Read(record.Body, record.IsTombstone, SyncPayloadForm.Journal);
            body.RequireSendable(reference.Kind, reference.Id, record.SpaceId);
            return new(reference.Kind, reference.Id, record.SpaceId, record.Version, body.Schema, body.Bytes(SyncPayloadForm.Cloud),
                record.IsTombstone);
        } catch (UnreadableSyncPayloadException) {
            return null;
        }
    }

    /// The journal once the cloud saved `uploaded`: each record it holds at
    /// exactly the version the cloud saved no longer waits to upload. A record
    /// written again since, or no longer held, is left as it is. One this device
    /// took back while it was on its way still waits behind what the cloud holds
    /// now, and is written past it. One that stands behind without waiting came
    /// from the cloud in place of what was sent, which is left to arrive.
    internal NativeSyncJournal Acknowledge(IReadOnlyList<UploadedRecord> uploaded) {
        var queued = new HashSet<string>(pending, StringComparer.Ordinal);
        List<string> behind = [];
        foreach (var upload in uploaded) {
            string name = upload.Record.Kind.RecordName(upload.Record.Id);
            if (!records.TryGetValue(name, out var record)) continue;
            int later = upload.Version.CompareTo(new SyncJournalRecord(record).Version);
            if (later == 0) queued.Remove(name);
            else if (later > 0 && queued.Contains(name)) behind.Add(name);
        }
        var acknowledged = new NativeSyncJournal(metadata.DeepClone().AsObject(), records, queued, stagedHistory);
        if (behind.Count == 0) return acknowledged;
        var draft = new Draft(acknowledged);
        foreach (string name in behind) draft.WriteAgain(name);
        return stagedHistory is { } staged ? draft.Finish().WithStagedHistory(staged) : draft.Finish();
    }

    /// Whether this journal, an update of `earlier`, left every record as it
    /// was, so the two differ only in which of them wait to upload.
    internal bool HoldsRecordsOf(NativeSyncJournal earlier) => ReferenceEquals(records, earlier.records);

    /// Whether `next`, an update of this journal, no longer holds what a record
    /// said, because the record was deleted.
    internal bool Forgets(NativeSyncJournal next) => !next.HoldsRecordsOf(this)
        && records.Any(held => new SyncJournalRecord(held.Value).Payload is not null
            && !(next.records.TryGetValue(held.Key, out var later) && (ReferenceEquals(later, held.Value) || new SyncJournalRecord(later).Payload is not null)));

    /// How this journal compares with `cloud`, every record the cloud holds;
    /// see `CloudContentComparison`. A journal that `holdsNothing` counts as
    /// empty. A cloud record this build cannot read is left out, as the
    /// transport leaves it out of everything else.
    ///
    /// Both sides compare in the CloudKit form. The cloud holds each date as
    /// the seconds since 1970 some client computed from its journal's seconds
    /// since 2001, so converting this device's dates the same way reproduces
    /// the cloud's to the bit when the content is the same: a date this device
    /// uploaded converts with the same arithmetic, and one it downloaded
    /// converts back exactly. Comparing in the journal's form would see the
    /// last bit of a converted date differ where nothing did.
    internal CloudContentComparison Comparing(IReadOnlyList<SyncRecord> cloud, bool holdsNothing) {
        IReadOnlyDictionary<string, JsonObject> device = holdsNothing ? new Dictionary<string, JsonObject>() : records;
        var arrived = new Dictionary<string, (Guid Space, bool IsTombstone, JsonNode Body)>(StringComparer.Ordinal);
        foreach (var record in cloud) {
            if (record.Schema is < 1 or > SyncRecordBody.NewestSchema) continue;
            try {
                var body = SyncRecordBody.Read(record.Body, record.IsTombstone, SyncPayloadForm.Cloud);
                body.RequireRecord(record.Kind, record.Id, record.SpaceId);
                arrived[record.Kind.RecordName(record.Id)] = (record.SpaceId, record.IsTombstone, body.Write(SyncPayloadForm.Cloud));
            } catch (UnreadableSyncPayloadException) {
                // Left out; see the summary.
            }
        }
        bool matches = arrived.Count == device.Count && device.All(held =>
            arrived.TryGetValue(held.Key, out var other) && new SyncJournalRecord(held.Value) is var record
            && record.SpaceId == other.Space && record.IsTombstone == other.IsTombstone
            && NativeSyncEvaluator.Equivalent(CloudForm(record), other.Body));
        return new(matches, device.Count, arrived.Count,
            device.Values.Select(json => new SyncJournalRecord(json))
                .Count(record => record.KindName == SyncRecordKind.Space.Name && record.Payload is not null),
            arrived.Count(record => record.Key.StartsWith(SyncRecordKind.Space.RecordPrefix, StringComparison.Ordinal) && !record.Value.IsTombstone));
    }

    /// The body of `record`, which this journal holds, in the CloudKit form, or
    /// as the journal holds it when no client reads it.
    private static JsonNode? CloudForm(SyncJournalRecord record) {
        try {
            return SyncRecordBody.Read(record.Body, record.IsTombstone, SyncPayloadForm.Journal).Write(SyncPayloadForm.Cloud);
        } catch (UnreadableSyncPayloadException) {
            return record.Body;
        }
    }

    #endregion

    #region Actions - Encoding

    public byte[] Read() => Encode();

    /// This journal, encoded within `limit` bytes. One that outgrew it gives up
    /// the records it keeps beside deletions, since syncing on matters more than
    /// weighing those again. Throws when even that is not enough.
    internal NativeSyncJournal Fitting(int limit = MaximumBytes) {
        if (Size() <= limit) return this;
        var lean = new NativeSyncJournal(metadata.DeepClone().AsObject(), records.ToDictionary(item => item.Key,
            item => new SyncJournalRecord(item.Value) is { KeptAt: not null } record ? record.KeepingNone() : item.Value,
            StringComparer.Ordinal), pending, stagedHistory);
        return lean.Size() <= limit ? lean : throw new BrowserRuleException(BrowserRule.SyncSizeLimit);
    }

    /// The bytes the encoded journal takes: everything around its records,
    /// then each record's own bytes and the commas between them, without
    /// ordering the records or writing them out.
    private long Size() {
        using var writer = new Utf8JsonWriter(Stream.Null);
        WriteTo(writer, []);
        writer.Flush();
        return writer.BytesCommitted + records.Values.Sum(record => (long)EncodedRecord(record).Length) + Math.Max(0, records.Count - 1);
    }

    private static byte[] EncodedRecord(JsonObject record) =>
        EncodedRecords.GetValue(record, static json => {
            var buffer = new ArrayBufferWriter<byte>(512);
            using (var writer = new Utf8JsonWriter(buffer)) json.WriteTo(writer);
            return buffer.WrittenSpan.ToArray();
        });

    private byte[] Encode() {
        long size = Size();
        if (size > MaximumBytes) throw new BrowserRuleException(BrowserRule.SyncSizeLimit);
        byte[] bytes = new byte[size];
        using var stream = new MemoryStream(bytes);
        WriteTo(stream);
        return bytes;
    }

    /// Writes the encoded journal to `stream`, `Size` bytes, a piece at a time.
    private void WriteTo(Stream stream) {
        using var writer = new Utf8JsonWriter(stream);
        WriteTo(writer, records.OrderBy(record => record.Key, StringComparer.Ordinal).Select(record => record.Value));
    }

    /// Stores the encoded journal in `file` without ever holding it whole.
    /// Throws when it outgrew what a client reads, and `StorageException`.
    internal void Write(SqliteConnection file) {
        long size = Size();
        if (size > MaximumBytes) throw new BrowserRuleException(BrowserRule.SyncSizeLimit);
        file.Write(StoragePart.Journal.Name, size, WriteTo);
    }

    /// Writes the journal with `encoded`, its records in the order they are kept.
    private void WriteTo(Utf8JsonWriter writer, IEnumerable<JsonObject> encoded) {
        writer.WriteStartObject();
        foreach (var (key, node) in metadata) {
            writer.WritePropertyName(key);
            if (node is null) writer.WriteNullValue();
            else node.WriteTo(writer);
        }
        writer.WritePropertyName(Key.Records);
        writer.WriteStartArray();
        foreach (var record in encoded) {
            writer.WriteRawValue(EncodedRecord(record), skipInputValidation: true);
            if (writer.BytesPending >= SqlitePartStream.PieceBytes) writer.Flush();
        }
        writer.WriteEndArray();
        writer.WritePropertyName(Key.PendingRecordIds);
        writer.WriteStartArray();
        foreach (var id in pending.Order(StringComparer.Ordinal))
            records[id][SyncJournalRecord.Key.Id]!.WriteTo(writer);
        writer.WriteEndArray();
        writer.WriteEndObject();
    }

    #endregion

    #region Mutators

    private static Dictionary<string, JsonObject> RecordMap(JsonArray values) {
        if (values.Count > MaximumRecords) throw new BrowserRuleException(BrowserRule.SyncRecordLimit);
        var result = new Dictionary<string, JsonObject>(StringComparer.Ordinal);
        foreach (var value in values) {
            NativeSyncEvaluator.ValidateRecord(value!.AsObject());
            if (!result.TryAdd(new SyncJournalRecord(value.AsObject()).Name, value.AsObject()))
                throw new BrowserRuleException(BrowserRule.DuplicateSyncRecord);
        }
        return result;
    }

    #endregion

    #region Types

    /// Per-Space history references whose sync records this journal already
    /// holds under `SyncedHistoryAndArchive`.
    private sealed record StagedHistorySnapshot(
        bool SyncedHistoryAndArchive,
        Dictionary<Guid, (IReadOnlyList<HistoryEntryState> Entries, HashSet<string> RecordNames)> Spaces);

    /// One update of the journal under way: copies of its records, of what
    /// waits to upload and of its clock, which a new journal takes only once
    /// the update completes, so a failed update changes nothing.
    private sealed class Draft {
        #region Variables

        public Dictionary<string, JsonObject> Records;
        public readonly HashSet<string> Pending;
        private readonly JsonObject fields;
        private ulong clock;

        #endregion

        #region Constructors

        public Draft(NativeSyncJournal journal) {
            fields = journal.metadata.DeepClone().AsObject();
            Records = new(journal.records, StringComparer.Ordinal);
            Pending = new(journal.pending, StringComparer.Ordinal);
            clock = SyncJson.ULong(fields[SyncJournalRecord.Key.LogicalClock]!);
        }

        #endregion

        #region Actions - Records

        /// Copies of `incoming`, records in the journal's form, by name, with
        /// the clock past every version they carry. Throws when one holds the
        /// last clock, which would leave this journal no version to write a
        /// later edit at.
        public Dictionary<string, JsonObject> Arrive(JsonArray incoming) {
            var arrived = RecordMap(incoming.DeepClone().AsArray());
            foreach (var record in arrived.Values) clock = Math.Max(clock, new SyncJournalRecord(record).Clock);
            if (clock == ulong.MaxValue) throw new BrowserRuleException(BrowserRule.SyncClockExhausted);
            return arrived;
        }

        /// The payloads by record name that `payloads` stage, each keeping the
        /// additive fields the record it replaces carried, skipping those of a
        /// Space in `cleaning`.
        public Dictionary<string, JsonObject> Desired(JsonArray payloads, IReadOnlySet<Guid> cleaning,
            HashSet<string>? preservedHistory = null) {
            var desired = new Dictionary<string, JsonObject>(StringComparer.Ordinal);
            foreach (var node in payloads) {
                var payload = node!.AsObject();
                if (cleaning.Contains(Id(PayloadSpace(payload)))) continue;
                var id = SyncJournalRecord.IdentityOf(payload);
                Records.TryGetValue(SyncJournalRecord.NameOf(id), out var previous);
                var previousPayload = previous is null ? null : new SyncJournalRecord(previous).Payload;
                // Closing and restoring a tab changes its record's kind, not the
                // tab: carry its additive fields across.
                var type = SyncPayloadType.Of(payload);
                if (previousPayload is null && type.Counterpart is { } counterpart
                    && Records.TryGetValue(counterpart.Kind.RecordName(Id(id[SyncJournalRecord.Key.Value])), out var other)
                    && new SyncJournalRecord(other).Payload is { } held)
                    previousPayload = SyncPayload.Envelope(type.Kind, type.Holding(counterpart.Subject(SyncPayload.ValueOf(held))));
                payload = NativeSyncCompatibility.Preserve(payload, previousPayload);
                string name = SyncJournalRecord.NameOf(SyncJournalRecord.IdentityOf(payload));
                if (preservedHistory?.Contains(name) == true || !desired.TryAdd(name, payload))
                    throw new BrowserRuleException(BrowserRule.DuplicateSyncRecord);
            }
            if (desired.Count + (preservedHistory?.Count ?? 0) > MaximumRecords)
                throw new BrowserRuleException(BrowserRule.SyncRecordLimit);
            return desired;
        }

        /// The record `payload` writes at the next version, keeping whatever
        /// else the record it replaces carried.
        public JsonObject Save(JsonObject payload) =>
            SyncJournalRecord.Saved(Records.GetValueOrDefault(SyncJournalRecord.NameOf(SyncJournalRecord.IdentityOf(payload))), payload,
                NextVersion());

        /// The tombstone of `previous` at the next version, deleted for
        /// `reason` at `now` in seconds since 2001.
        public JsonObject Delete(JsonObject previous, SyncDeletionReason reason, double now) {
            if (!double.IsFinite(now)) throw new BrowserRuleException(BrowserRule.InvalidSyncDate);
            return SyncJournalRecord.Deleted(previous, NextVersion(), reason, now);
        }

        /// Writes the record `name` names at the next version as it stands.
        public void WriteAgain(string name) {
            var json = Records[name].DeepClone().AsObject();
            json[SyncJournalRecord.Key.Version] = NextVersion();
            Records[name] = json;
            Pending.Add(name);
        }

        /// Opens the tab of `deletion` again as `before` held it, at `now` in
        /// seconds since 2001, so that an edit or a close another device made,
        /// which may have yet to arrive, still wins: this device's own deletion
        /// that the cloud has not saved is undone, and any other is written just
        /// past. The tab leaves the archive, whose record stays beside its
        /// deletion to be weighed against the person's close.
        public void TakeBack(SyncJournalRecord deletion, SyncJournalRecord before, double now) {
            var device = fields[SyncJournalRecord.Key.DeviceId]!;
            if (Pending.Contains(deletion.Name) && deletion.Version.DeviceId == Id(device)) Records[deletion.Name] = before.Json.DeepClone().AsObject();
            else {
                clock = Math.Max(clock, deletion.Clock + 1);
                Records[deletion.Name] = SyncJournalRecord.Saved(deletion.Json, before.Payload!, SyncJournalRecord.VersionOf(deletion.Clock + 1, device));
                Pending.Add(deletion.Name);
            }
            string archive = SyncRecordKind.Archive.RecordName(deletion.Id);
            if (!Records.TryGetValue(archive, out var json) || new SyncJournalRecord(json) is not { IsTombstone: false } archived) return;
            Records[archive] = new SyncJournalRecord(Delete(json, SyncDeletionReason.Superseded, now)).Keeping(archived, now);
            Pending.Add(archive);
        }

        /// The journal the update made.
        public NativeSyncJournal Finish() {
            if (Records.Count > MaximumRecords) throw new BrowserRuleException(BrowserRule.SyncRecordLimit);
            fields[SyncJournalRecord.Key.LogicalClock] = clock;
            return new(fields, Records, Pending);
        }

        private JsonObject NextVersion() {
            if (clock == ulong.MaxValue) throw new BrowserRuleException(BrowserRule.SyncClockExhausted);
            return SyncJournalRecord.VersionOf(++clock, fields[SyncJournalRecord.Key.DeviceId]!);
        }

        #endregion
    }

    #endregion
}
