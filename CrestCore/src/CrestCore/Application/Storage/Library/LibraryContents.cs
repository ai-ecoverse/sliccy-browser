using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// What the library's files say together: the session and the journal their
/// rows make, as the ledger the next save writes against, and the rows only
/// storage reads.
internal sealed record LibraryContents(LibraryLedger Ledger, int SyncedFieldsVersion, IReadOnlyDictionary<string, byte[]> Receipts,
    OlderVersionStamp? OlderCopy) {
    #region Static Variables

    private static readonly Dictionary<(LibraryListKind Kind, string Space), LibraryList> NoLists = [];

    #endregion

    #region Actions - Decoding

    /// Decodes `entries`, every row of the files that hold the session. A row
    /// of a Space no file holds is left for the next save to remove. Throws as
    /// `StoredSession.IsUndecodable` names, or `Rejected`.
    public static LibraryContents Decode(IReadOnlyList<LibraryEntry> entries) {
        var rows = entries.ToLookup(entry => entry.Kind);
        var receipts = rows[LibraryEntryKind.Receipt].ToDictionary(entry => entry.Key, entry => entry.Data!, StringComparer.Ordinal);
        var copy = rows[LibraryEntryKind.OlderCopy].FirstOrDefault() is { } stamp ? OlderVersionStamp.Decode(stamp.Decode()) : null;
        var journal = NativeSyncJournal.Read(entries);
        if (rows[LibraryEntryKind.Session].FirstOrDefault() is not { } row) {
            // A library with a Space but no session lost a row it cannot do without.
            if (rows[LibraryListKind.Spaces.Kind].Any()) throw new BrowserRuleException(BrowserRule.InvalidSavedState);
            return new(new(session: null, journal, sessionRow: null, LibraryList.Empty, NoLists), SyncedFieldsVersion: 0, receipts, copy);
        }
        var lists = LibraryListKind.All.SelectMany(kind => rows[kind.Kind].GroupBy(entry => entry.Space)
            .Select(items => (List: (kind, items.Key), Items: Decode(kind, items)))).ToDictionary(list => list.List, list => list.Items);
        var spaces = Decode(LibraryListKind.Spaces, rows[LibraryListKind.Spaces.Kind]);
        var document = row.Decode();
        var session = StoredSessionCodec.DecodeSession(document) with {
            Spaces = [.. spaces.Items.Cast<SpaceState>().Select((space, index) => LibraryListKind.All.Aggregate(space, (holding, kind) =>
                lists.TryGetValue((kind, spaces.Keys[index]), out var list) ? kind.Holding(holding, list.Items) : holding))]
        };
        // The ledger knows each list by the one the session holds, so a list nothing edited is never compared.
        for (int index = 0; index < session.Spaces.Count; index++)
            foreach (var kind in LibraryListKind.All)
                if (lists.TryGetValue((kind, spaces.Keys[index]), out var list))
                    lists[(kind, spaces.Keys[index])] = list.Holding(kind.Items(session.Spaces[index]));
        return new(new(session, journal, row.Data, spaces, lists), StoredSessionCodec.StoredSyncedFieldsVersion(document), receipts, copy);
    }

    private static LibraryList Decode(LibraryListKind kind, IEnumerable<LibraryEntry> rows) {
        var ordered = rows.OrderBy(entry => entry.Place).ToArray();
        return new([.. ordered.Select(entry => kind.Decode(entry.Decode()))], [.. ordered.Select(entry => entry.Key)],
            [.. ordered.Select(entry => entry.Place)]);
    }

    #endregion
}
