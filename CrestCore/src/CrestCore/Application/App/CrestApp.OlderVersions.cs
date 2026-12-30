using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

public sealed partial class CrestApp {
    #region Actions - Older versions

    /// `session` and `journal` with what an older version changed in the copy
    /// it opened, combined as two devices' changes are, then saved. What stays
    /// on this device and never syncs, such as a page with a local address, is
    /// kept from both sides. When it can't be combined, the older version's
    /// file is set aside and the session goes on without it.
    private (SessionState Session, NativeSyncJournal Journal) TakeBack(OlderVersionCopy.Change older, SessionState session, NativeSyncJournal journal) {
        var target = storage!;
        try {
            var combined = Combined(older, session, journal);
            target.TakeBack(combined.Session, combined.Journal);
            return combined;
        } catch (Exception error) when (error is BrowserRuleException or InvalidOperationException or KeyNotFoundException or ArgumentException
            or StorageException) {
            try {
                target.PreserveOlderCopy();
            } catch (Exception failed) when (failed is IOException or UnauthorizedAccessException) {
                // The session opens all the same.
            }
            return (session, journal);
        }
    }

    private (SessionState Session, NativeSyncJournal Journal) Combined(OlderVersionCopy.Change older, SessionState session, NativeSyncJournal journal) {
        // A copy no older version staged into holds a seed, or nothing it changed.
        if (older.Stored is not { Session: { DisposableSeedMarker: null } changed, Journal: { } staged }) return (session, journal);
        var now = clock.Now;
        changed = staged.Adopting(changed, older.Stored.SyncedFieldsVersion);
        staged = staged.Stage(changed, SyncDeletionReason.Superseded, StoredSessionCodec.Seconds(now));
        var records = staged.RecordsFor(journal);
        var emptySpace = SpaceTemplate.Ordinary.Make(ids.Next(), ids.Next(), ids.Next, number: 1, now);
        var merged = NativeSyncSessionTransition.Prepare(journal, session, records, replacing: false, now, emptySpace, access: null, ids);
        var spaces = merged.Session.Spaces.ToArray();
        bool added = false;
        foreach (var (kind, held) in LibraryListKind.Synced.Select(kind => (kind, spaces.SelectMany(kind.Items).Select(kind.Identity).ToHashSet())))
            for (int index = 0; index < spaces.Length; index++) {
                if (changed.Space(spaces[index].Id) is not { } source) continue;
                object[] own = [.. kind.Items(source).Where(item => kind.RecordName(item) is var name && !staged.HoldsLive(name)
                    && !staged.HoldsRecord(name) && older.Before?.Unsynced.Contains(name) == false && held.Add(kind.Identity(item)))];
                if (own.Length == 0) continue;
                spaces[index] = kind.Holding(spaces[index], kind.Adding(kind.Items(spaces[index]), own));
                added = true;
            }
        var result = added ? NativeSessionMaintenance.Repair(merged.Session with { Spaces = spaces }, now, null, ids, out _) : merged.Session;
        return (result, merged.Journal.Owing(staged).Fitting());
    }

    #endregion
}
