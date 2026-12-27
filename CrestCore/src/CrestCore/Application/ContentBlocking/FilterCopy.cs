using System.Text.Json.Nodes;

namespace CrestCore.Application;

/// What the device holds of one download: its text's digest, or null
/// before a download succeeded; the validators that download gave; when the
/// copy was last brought up to date and when it is due again; how long the
/// list says a copy stays current; how many attempts in a row failed; and,
/// for a list, what it calls itself.
internal sealed record FilterCopy(string? Digest, string? EntityTag, string? LastModified, DateTimeOffset? UpdatedAt,
    DateTimeOffset DueAt, TimeSpan Refresh, int Failures, string? Title = null, bool TooLarge = false,
    bool Native = false) {
    #region Types

    /// How the library's state file spells a copy's members.
    private static class Key {
        public const string Digest = "digest";
        public const string EntityTag = "entityTag";
        public const string LastModified = "lastModified";
        public const string UpdatedAt = "updatedAt";
        public const string DueAt = "dueAt";
        public const string Refresh = "refresh";
        public const string Failures = "failures";
        public const string Title = "title";
        public const string TooLarge = "tooLarge";
        public const string Native = "native";
    }

    #endregion

    #region Actions - Coding

    /// The copy as the library's state file keeps it.
    public JsonObject Encoded() => new() {
        [Key.Digest] = Digest,
        [Key.EntityTag] = EntityTag,
        [Key.LastModified] = LastModified,
        [Key.UpdatedAt] = UpdatedAt?.ToUnixTimeSeconds(),
        [Key.DueAt] = DueAt.ToUnixTimeSeconds(),
        [Key.Refresh] = (long)Refresh.TotalSeconds,
        [Key.Failures] = Failures,
        [Key.Title] = Title,
        [Key.TooLarge] = TooLarge,
        [Key.Native] = Native
    };

    /// The copy the state file kept in `state`; a member it lacks takes
    /// its default, and a missing refresh takes `usualRefresh`.
    public static FilterCopy Decoded(JsonObject state, TimeSpan usualRefresh) {
        long? updated = state[Key.UpdatedAt]?.GetValue<long>();
        return new(state[Key.Digest]?.GetValue<string>(), state[Key.EntityTag]?.GetValue<string>(),
            state[Key.LastModified]?.GetValue<string>(), updated is { } seconds ? DateTimeOffset.FromUnixTimeSeconds(seconds) : null,
            DateTimeOffset.FromUnixTimeSeconds(state[Key.DueAt]?.GetValue<long>() ?? 0),
            TimeSpan.FromSeconds(state[Key.Refresh]?.GetValue<long>() ?? (long)usualRefresh.TotalSeconds),
            state[Key.Failures]?.GetValue<int>() ?? 0, state[Key.Title]?.GetValue<string>(),
            state[Key.TooLarge]?.GetValue<bool>() ?? false, state[Key.Native]?.GetValue<bool>() ?? false);
    }

    /// The digest a kept state names, read before the rest so a copy
    /// whose text is gone can be left out.
    public static string? DigestIn(JsonObject state) => state[Key.Digest]?.GetValue<string>();

    #endregion
}
