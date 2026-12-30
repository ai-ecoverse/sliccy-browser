using System.Globalization;
using System.Text;
using System.Text.Json.Nodes;

namespace CrestCore.Application;

public sealed partial class NativeSyncJournal {
    #region Variables

    /// This device's identity in the versions it writes.
    internal Guid DeviceId => Id(metadata[SyncJournalRecord.Key.DeviceId]);

    private ulong Clock => SyncJson.ULong(metadata[SyncJournalRecord.Key.LogicalClock]!);

    #endregion

    #region Actions - Library

    /// Tells `changes` the rows that differ from `written`, the journal the
    /// library holds, or every row without one: each record in the file of
    /// what it describes, with whether it waits to upload, and the clock in
    /// each file whose records changed.
    internal void Write(LibraryChanges changes, NativeSyncJournal? written) {
        if (ReferenceEquals(this, written)) return;
        var touched = new HashSet<LibraryFile>();
        if (written is null || !HoldsRecordsOf(written) || !pending.SetEquals(written.pending)) {
            foreach (var (name, record) in records) {
                bool uploads = pending.Contains(name);
                if (written is not null && written.records.TryGetValue(name, out var held) && uploads == written.pending.Contains(name)
                    && (ReferenceEquals(held, record) || EncodedRecord(held).AsSpan().SequenceEqual(EncodedRecord(record)))) continue;
                Changed(name, new(LibraryEntryKind.Record, "", name, Place: 0, uploads, EncodedRecord(record)));
            }
            foreach (string name in written?.records.Keys.Where(name => !records.ContainsKey(name)) ?? [])
                Changed(name, LibraryEntry.Removed(LibraryEntryKind.Record, "", name));
        }
        var kept = WithoutClock(metadata);
        if (written is null || !LibraryEntry.Encode(kept).AsSpan().SequenceEqual(LibraryEntry.Encode(WithoutClock(written.metadata)))) {
            changes.Add(LibraryFile.Spaces, LibraryEntry.Only(LibraryEntryKind.Journal, LibraryEntry.Encode(kept)));
            touched.Add(LibraryFile.Spaces);
        }
        if (touched.Count == 0 && Clock != written?.Clock) touched.Add(LibraryFile.Spaces);
        foreach (var file in touched)
            changes.Add(file, LibraryEntry.Only(LibraryEntryKind.Clock, Encoding.ASCII.GetBytes(Clock.ToString(CultureInfo.InvariantCulture))));

        void Changed(string name, LibraryEntry entry) {
            var file = LibraryFile.HoldingRecord(name);
            touched.Add(file);
            changes.Add(file, entry);
        }
    }

    /// The journal `entries`, every row of the files that hold it, store, or
    /// null when they store none. Its clock is the highest any of them holds.
    internal static NativeSyncJournal? Read(IReadOnlyList<LibraryEntry> entries) {
        if (entries.FirstOrDefault(entry => entry.Kind == LibraryEntryKind.Journal) is not { } kept) return null;
        var source = kept.Decode();
        source[SyncJournalRecord.Key.LogicalClock] = entries.Where(entry => entry.Kind == LibraryEntryKind.Clock)
            .Select(entry => ulong.Parse(Encoding.ASCII.GetString(entry.Data!), CultureInfo.InvariantCulture)).DefaultIfEmpty(0UL).Max();
        var stored = entries.Where(entry => entry.Kind == LibraryEntryKind.Record).Select(entry => (Record: entry.Decode(), entry.Uploads)).ToArray();
        source[Key.PendingRecordIds] = new JsonArray([.. stored.Where(record => record.Uploads)
            .Select(record => record.Record[SyncJournalRecord.Key.Id]!.DeepClone())]);
        source[Key.Records] = new JsonArray([.. stored.Select(record => (JsonNode?)record.Record)]);
        return new(source);
    }

    /// Whether the journal holds the record `name` names, and not its deletion.
    internal bool HoldsLive(string name) => records.TryGetValue(name, out var record) && !new SyncJournalRecord(record).IsTombstone;

    #endregion

    #region Actions - Older versions

    /// Whether the journal holds the record `name` names, or its deletion.
    internal bool HoldsRecord(string name) => records.ContainsKey(name);

    /// Copies of every record, for `journal` to merge as another device's: one
    /// of a kind that never moves between Spaces is left out where `journal`
    /// holds it in another, and none carries what a device keeps to itself.
    internal JsonArray RecordsFor(NativeSyncJournal journal) {
        var copies = new JsonArray();
        foreach (var (name, json) in records) {
            var record = new SyncJournalRecord(json);
            if (!record.Reference.Kind.MovesBetweenSpaces && journal.SpaceOf(name) is { } held && held != record.SpaceId) continue;
            var copy = json.DeepClone().AsObject();
            foreach (string own in new[] {
                SyncJournalRecord.Key.BeforeDeletion, SyncJournalRecord.Key.RestoredArchiveAt, SyncJournalRecord.Key.KeptAt, SyncJournalRecord.Key.Outlived
            }) copy.Remove(own);
            copies.Add((JsonNode?)copy);
        }
        return copies;
    }

    /// This journal, which merged the records of `other`, with those it took
    /// from there and `other` had not uploaded yet waiting to upload here.
    internal NativeSyncJournal Owing(NativeSyncJournal other) {
        string[] owed = [.. other.pending.Where(name => !pending.Contains(name) && records.TryGetValue(name, out var record)
            && new SyncJournalRecord(record).Version.Equals(new SyncJournalRecord(other.records[name]).Version))];
        return owed.Length == 0 ? this : new(metadata, records, new(pending.Concat(owed), StringComparer.Ordinal), stagedHistory);
    }

    #endregion

    #region Actions - Rows

    /// The members the journal keeps beside its records, with the clock at
    /// zero: each file keeps its own.
    private static JsonObject WithoutClock(JsonObject metadata) {
        var kept = metadata.DeepClone().AsObject();
        kept[SyncJournalRecord.Key.LogicalClock] = 0;
        return kept;
    }

    #endregion
}
