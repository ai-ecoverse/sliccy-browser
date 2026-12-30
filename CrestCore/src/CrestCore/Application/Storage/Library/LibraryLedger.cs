using CrestCore.Contracts;

namespace CrestCore.Application;

/// What the library's files hold: the session and the journal as they were
/// last written, and the row and place of every item of every list. A save
/// writes only the rows that differ from it. Immutable: a save that fails
/// leaves the ledger as it was.
internal sealed class LibraryLedger {
    #region Static Variables

    public static readonly LibraryLedger Empty = new(session: null, journal: null, sessionRow: null, LibraryList.Empty,
        new Dictionary<(LibraryListKind Kind, string Space), LibraryList>());

    #endregion

    #region Variables

    public SessionState? Session { get; }
    public NativeSyncJournal? Journal { get; }

    /// The session's own row, as its file holds it.
    private readonly byte[]? sessionRow;
    private readonly LibraryList spaces;
    private readonly IReadOnlyDictionary<(LibraryListKind Kind, string Space), LibraryList> lists;

    #endregion

    #region Constructors

    public LibraryLedger(SessionState? session, NativeSyncJournal? journal, byte[]? sessionRow, LibraryList spaces,
        IReadOnlyDictionary<(LibraryListKind Kind, string Space), LibraryList> lists) {
        Session = session;
        Journal = journal;
        this.sessionRow = sessionRow;
        this.spaces = spaces;
        this.lists = lists;
    }

    #endregion

    #region Actions - Changes

    /// This ledger once the files hold `session` and `journal`, each kept as it
    /// is when null, telling `changes` every row that takes. `syncedFields` is
    /// the version of the synced fields the session could hold.
    public LibraryLedger Holding(SessionState? session, NativeSyncJournal? journal, LibraryChanges changes,
        int syncedFields = StoredSessionCodec.SyncedFieldsVersion) {
        journal?.Write(changes, Journal);
        if (session is null) return new(Session, journal ?? Journal, sessionRow, spaces, lists);
        var row = LibraryEntry.Encode(StoredSessionCodec.EncodeStored(session with { Spaces = [] }, syncedFields));
        if (!row.AsSpan().SequenceEqual(sessionRow)) changes.Add(LibraryFile.Spaces, LibraryEntry.Only(LibraryEntryKind.Session, row));
        var kept = spaces.Following(LibraryListKind.Spaces, "", [.. session.Spaces.Select(LibraryListKind.WithoutLists)],
            entry => changes.Add(LibraryFile.Spaces, entry));
        var next = new Dictionary<(LibraryListKind Kind, string Space), LibraryList>();
        for (int index = 0; index < session.Spaces.Count; index++)
            foreach (var kind in LibraryListKind.All)
                next[(kind, kept.Keys[index])] = (lists.GetValueOrDefault((kind, kept.Keys[index])) ?? LibraryList.Empty)
                    .Following(kind, kept.Keys[index], kind.Items(session.Spaces[index]), entry => changes.Add(kind.File, entry));
        foreach (var (list, held) in lists.Where(list => !next.ContainsKey(list.Key)))
            foreach (string key in held.Keys) changes.Add(list.Kind.File, LibraryEntry.Removed(list.Kind.Kind, list.Space, key));
        return new(session, journal ?? Journal, row, kept, next);
    }

    /// Whether going from this ledger to `next` forgets something the person
    /// had: a visit, a closed tab that isn't open again, or a Space. A visit
    /// that a full history drops from its end to make room was not asked for,
    /// so it doesn't count.
    public bool Forgets(LibraryLedger next) {
        if (ReferenceEquals(Session, next.Session) || Session is null) return false;
        if (spaces.Keys.Except(next.spaces.Keys, StringComparer.Ordinal).Any()) return true;
        var open = new Lazy<HashSet<string>>(() => next.lists.Where(list => list.Key.Kind == LibraryListKind.Tabs)
            .SelectMany(list => list.Value.Keys).ToHashSet(StringComparer.Ordinal));
        return lists.Any(list => list.Key.Kind == LibraryListKind.History && !ReferenceEquals(list.Value, next.lists[list.Key])
                && Gone(list.Value, next.lists[list.Key], HistoryEntryState.MaximumEntries).Any())
            || lists.Any(list => list.Key.Kind == LibraryListKind.ArchivedTabs && !ReferenceEquals(list.Value, next.lists[list.Key])
                && Gone(list.Value, next.lists[list.Key], int.MaxValue).Any(key => !open.Value.Contains(key)));
    }

    /// Whether going from this ledger to `next` leaves behind something that
    /// was removed: from the session, or later from the journal, which goes on
    /// holding it until it stages the removal.
    public bool LeavesBehind(LibraryLedger next) => Forgets(next) || Journal is { } held && next.Journal is { } later && held.Forgets(later);

    /// The rows of `held` that `later` lacks, but those a list of `maximum`
    /// items dropped from its end.
    private static IEnumerable<string> Gone(LibraryList held, LibraryList later, int maximum) {
        var stays = later.Keys.ToHashSet(StringComparer.Ordinal);
        var keys = held.Keys.AsEnumerable();
        if (held.Keys.Count >= maximum) keys = keys.Reverse().SkipWhile(key => !stays.Contains(key));
        return keys.Where(key => !stays.Contains(key));
    }

    #endregion
}
