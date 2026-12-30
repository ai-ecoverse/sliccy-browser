using System.Text.Json.Nodes;

namespace CrestCore.Application;

/// What the library knows of the copy it keeps for older versions, as it was
/// when the library wrote it or moved from it: enough to tell that an older
/// version changed it since. `Parts` are the digests of its session parts and
/// device tables by name. `Unsynced` names the items it held that no sync
/// record describes, by the name their record would have: one of them that
/// the library no longer holds was removed, not made by the older version.
/// `Owed` says that it still holds something the person removed since.
internal sealed record OlderVersionStamp(DateTimeOffset At, long Length, long ModifiedAt, IReadOnlyDictionary<string, string> Parts,
    IReadOnlySet<string> Unsynced, bool Owed) {
    #region Types

    private static class Key {
        public const string At = "at";
        public const string Length = "length";
        public const string ModifiedAt = "modifiedAt";
        public const string Parts = "parts";
        public const string Unsynced = "unsynced";
        public const string Owed = "owed";
    }

    #endregion

    #region Static Variables

    /// How long the copy may stay as it is while the library changes.
    private static readonly TimeSpan Lasts = TimeSpan.FromDays(1);

    #endregion

    #region Actions - Age

    /// Whether the copy is due to be written again at `now`. A clock set back
    /// makes it due too.
    public bool IsDue(DateTimeOffset now) => Owed || (now - At).Duration() >= Lasts;

    #endregion

    #region Actions - Encoding

    public LibraryEntry Encode() => LibraryEntry.Only(LibraryEntryKind.OlderCopy, LibraryEntry.Encode(new JsonObject {
        [Key.At] = At.ToUnixTimeMilliseconds(),
        [Key.Length] = Length,
        [Key.ModifiedAt] = ModifiedAt,
        [Key.Parts] = new JsonObject(Parts.Select(part => KeyValuePair.Create(part.Key, (JsonNode?)part.Value))),
        [Key.Unsynced] = new JsonArray([.. Unsynced.Order(StringComparer.Ordinal).Select(name => (JsonNode?)name)]),
        [Key.Owed] = Owed
    }));

    public static OlderVersionStamp Decode(JsonObject value) => new(DateTimeOffset.FromUnixTimeMilliseconds(value[Key.At]!.GetValue<long>()),
        value[Key.Length]!.GetValue<long>(), value[Key.ModifiedAt]!.GetValue<long>(),
        value[Key.Parts]!.AsObject().ToDictionary(part => part.Key, part => part.Value!.GetValue<string>(), StringComparer.Ordinal),
        value[Key.Unsynced]!.AsArray().Select(name => name!.GetValue<string>()).ToHashSet(StringComparer.Ordinal),
        value[Key.Owed]!.GetValue<bool>());

    #endregion
}
