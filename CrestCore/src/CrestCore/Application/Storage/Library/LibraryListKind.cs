using System.Text.Json.Nodes;

using CrestCore.Contracts;

namespace CrestCore.Application;

/// A list a Space holds, which the library stores one row an item: the file
/// it lives in, and how its items are named, written and read.
internal sealed class LibraryListKind {
    #region Static Variables

    public static readonly LibraryListKind Folders = Make(new("folder"), LibraryFile.Spaces, space => space.Folders, folder => folder.Id,
        StoredSessionCodec.Encode, StoredSessionCodec.DecodeFolder, (space, folders) => space with { Folders = folders });

    public static readonly LibraryListKind Tabs = Make(new("tab"), LibraryFile.Spaces, space => space.Tabs, tab => tab.Id,
        StoredSessionCodec.Encode, StoredSessionCodec.DecodeTab, (space, tabs) => space with { Tabs = tabs }, SyncRecordKind.Tab);

    public static readonly LibraryListKind SplitGroups = Make(new("split"), LibraryFile.Spaces, space => space.SplitGroups, group => group.Id,
        StoredSessionCodec.Encode, StoredSessionCodec.DecodeSplitGroup, (space, groups) => space with { SplitGroups = groups });

    public static readonly LibraryListKind ArchivedTabs = Make(new("archived_tab"), LibraryFile.Archive, space => space.ArchivedTabs,
        archived => archived.Tab.Id, StoredSessionCodec.Encode, StoredSessionCodec.DecodeArchivedTab,
        (space, archived) => space with { ArchivedTabs = archived }, SyncRecordKind.Archive, archived => archived.ArchivedAt);

    public static readonly LibraryListKind History = Make(new("visit"), LibraryFile.History, space => space.History, entry => entry.Id,
        StoredSessionCodec.Encode, StoredSessionCodec.DecodeHistoryEntry, (space, history) => space with { History = history }, SyncRecordKind.History, entry => entry.LastVisitedAt);

    /// Every list a Space holds.
    public static IReadOnlyList<LibraryListKind> All { get; } = [Folders, Tabs, SplitGroups, ArchivedTabs, History];

    /// The lists whose items each sync as a record of their own, or stay on
    /// this device, as a page with a local address does.
    public static IReadOnlyList<LibraryListKind> Synced { get; } = [Tabs, ArchivedTabs, History];

    /// The Spaces themselves, each without its lists.
    public static readonly LibraryListKind Spaces = new(new("space"), LibraryFile.Spaces, _ => [], space => ((SpaceState)space).Id,
        space => StoredSessionCodec.Encode((SpaceState)space), StoredSessionCodec.DecodeSpace, (space, _) => space);

    #endregion

    #region Variables

    public LibraryEntryKind Kind { get; }
    public LibraryFile File { get; }

    /// The list `space` holds.
    public Func<SpaceState, IReadOnlyList<object>> Items { get; }

    /// The kind of the sync record that describes an item, for `Synced`.
    private readonly SyncRecordKind? record;

    /// When an item of a list the newest leads was made; null for a list the
    /// person orders.
    private readonly Func<object, DateTimeOffset>? made;

    public Func<object, Guid> Identity { get; }
    public Func<object, JsonObject> Encode { get; }
    public Func<JsonNode?, object> Decode { get; }

    /// `space` holding the items in place of the list it held.
    public Func<SpaceState, IReadOnlyList<object>, SpaceState> Holding { get; }

    #endregion

    #region Constructors

    private LibraryListKind(LibraryEntryKind kind, LibraryFile file, Func<SpaceState, IReadOnlyList<object>> items, Func<object, Guid> identity,
        Func<object, JsonObject> encode, Func<JsonNode?, object> decode, Func<SpaceState, IReadOnlyList<object>, SpaceState> holding,
        SyncRecordKind? record = null, Func<object, DateTimeOffset>? made = null) {
        Kind = kind;
        File = file;
        Items = items;
        Identity = identity;
        Encode = encode;
        Decode = decode;
        Holding = holding;
        this.record = record;
        this.made = made;
    }

    private static LibraryListKind Make<T>(LibraryEntryKind kind, LibraryFile file, Func<SpaceState, IReadOnlyList<T>> items,
        Func<T, Guid> identity, Func<T, JsonObject> encode, Func<JsonNode?, T> decode, Func<SpaceState, IReadOnlyList<T>, SpaceState> holding,
        SyncRecordKind? record = null, Func<T, DateTimeOffset>? made = null) where T : class =>
        new(kind, file, items, item => identity((T)item), item => encode((T)item), decode, (space, list) => holding(space, [.. list.Cast<T>()]), record,
            made is null ? null : item => made((T)item));

    #endregion

    #region Actions - Items

    /// The name of the sync record that describes `item`, whether or not there is one.
    public string RecordName(object item) => record!.RecordName(Identity(item));

    /// `items` with `added`, where the list would have put them.
    public IReadOnlyList<object> Adding(IReadOnlyList<object> items, IReadOnlyList<object> added) =>
        made is null ? [.. items, .. added] : [.. items.Concat(added).OrderByDescending(made)];

    /// `space` without its lists, as the Spaces file stores it.
    public static SpaceState WithoutLists(SpaceState space) =>
        space with { Folders = [], Tabs = [], SplitGroups = [], ArchivedTabs = [], History = [] };

    #endregion
}
