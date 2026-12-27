using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// One split's synced metadata: its name, emoji icon, tint, collapse and compactness, each
/// with the clock of its last edit, so edits on different devices merge per
/// field.
internal sealed record SplitGroupPayload(
    Guid Id,
    string? CustomTitle,
    SyncTime? TitleModifiedAt,
    string? CustomIconSymbol,
    SyncTime? IconModifiedAt,
    BrandColor? Tint,
    SyncTime? TintModifiedAt,
    bool IsCollapsed,
    SyncTime? CollapseModifiedAt,
    bool? IsCompact,
    SyncTime? CompactModifiedAt,
    bool IsCollapsedToIcons,
    SyncTime? IconCollapseModifiedAt) {
    #region Static Variables

    /// The members a split's metadata carries; a record keeps what a newer
    /// build writes beside them.
    public static IReadOnlyList<string> Members { get; } =
        [StoredSessionCodec.Key.Id, .. SplitChoice.All.SelectMany(choice => new[] { choice.ValueKey, choice.ClockKey })];

    /// The synced fields version from which the stored session keeps whether a
    /// split is compact and whether it collapses to icons; see
    /// `StoredSessionCodec.SyncedFieldsVersion`.
    private const int CompactnessSince = 2;

    #endregion

    #region Actions - Coding

    /// The splits `groups` names, as every client reads them: a blank name is
    /// none, an icon that is no emoji is none, each clock is whole
    /// milliseconds, and a split named twice keeps each field from the copy
    /// that edited it later, the later copy winning a tie.
    public static IReadOnlyList<SplitGroupPayload> Normalized(JsonArray groups, SyncPayloadForm form) {
        var result = new List<SplitGroupPayload>();
        var positions = new Dictionary<Guid, int>();
        foreach (var item in groups) {
            var candidate = Read(new SyncPayloadReader(item, form));
            if (positions.TryGetValue(candidate.Id, out int position))
                result[position] = SplitChoice.All.Aggregate(candidate, (value, choice) => choice.Merged(value, result[position]));
            else {
                positions[candidate.Id] = result.Count;
                result.Add(candidate);
            }
        }
        return result;
    }

    /// One split as every client reads it; see `Normalized`.
    private static SplitGroupPayload Read(SyncPayloadReader value) {
        string? title = value.OptionalText(StoredSessionCodec.Key.CustomTitle)?.Trim();
        return new(value.WrappedIdentity(StoredSessionCodec.Key.Id), string.IsNullOrEmpty(title) ? null : title,
            value.OptionalTime(StoredSessionCodec.Key.TitleModifiedAt)?.ToWholeMilliseconds(),
            EmojiIcon.Parse(value.OptionalText(StoredSessionCodec.Key.CustomIconSymbol)) is { } icon
                ? TabIconMode.EmojiPrefix + icon.Emoji : null,
            value.OptionalTime(StoredSessionCodec.Key.IconModifiedAt)?.ToWholeMilliseconds(),
            value.Value[StoredSessionCodec.Key.Tint] is { } tint ? SpacePayload.Color(tint) : null,
            value.OptionalTime(StoredSessionCodec.Key.TintModifiedAt)?.ToWholeMilliseconds(),
            value.OptionalFlag(StoredSessionCodec.Key.IsCollapsed) ?? false,
            value.OptionalTime(StoredSessionCodec.Key.CollapseModifiedAt)?.ToWholeMilliseconds(),
            value.OptionalFlag(StoredSessionCodec.Key.IsCompact),
            value.OptionalTime(StoredSessionCodec.Key.CompactModifiedAt)?.ToWholeMilliseconds(),
            value.OptionalFlag(StoredSessionCodec.Key.IsCollapsedToIcons) ?? false,
            value.OptionalTime(StoredSessionCodec.Key.IconCollapseModifiedAt)?.ToWholeMilliseconds());
    }

    public JsonObject Encode(SyncPayloadForm form) {
        var value = new JsonObject { [StoredSessionCodec.Key.Id] = StoredSessionCodec.WrappedIdentity(Id) };
        if (CustomTitle is not null) value[StoredSessionCodec.Key.CustomTitle] = CustomTitle;
        if (TitleModifiedAt is { } titled) value[StoredSessionCodec.Key.TitleModifiedAt] = form.Seconds(titled);
        if (CustomIconSymbol is not null) value[StoredSessionCodec.Key.CustomIconSymbol] = CustomIconSymbol;
        if (IconModifiedAt is { } iconed) value[StoredSessionCodec.Key.IconModifiedAt] = form.Seconds(iconed);
        if (Tint is { } tint) value[StoredSessionCodec.Key.Tint] = StoredSessionCodec.Encode(tint);
        if (TintModifiedAt is { } tinted) value[StoredSessionCodec.Key.TintModifiedAt] = form.Seconds(tinted);
        if (IsCollapsed) value[StoredSessionCodec.Key.IsCollapsed] = true;
        if (CollapseModifiedAt is { } collapsedAt) value[StoredSessionCodec.Key.CollapseModifiedAt] = form.Seconds(collapsedAt);
        if (IsCompact is { } compact) value[StoredSessionCodec.Key.IsCompact] = compact;
        if (CompactModifiedAt is { } compactedAt) value[StoredSessionCodec.Key.CompactModifiedAt] = form.Seconds(compactedAt);
        if (IsCollapsedToIcons) value[StoredSessionCodec.Key.IsCollapsedToIcons] = true;
        if (IconCollapseModifiedAt is { } iconCollapsedAt)
            value[StoredSessionCodec.Key.IconCollapseModifiedAt] = form.Seconds(iconCollapsedAt);
        return value;
    }

    #endregion

    #region Actions - Upgrading

    /// Whether `group`, a split as a record holds it, has a field that a
    /// session of the synced fields `version` could not hold.
    public static bool HoldsAdded(JsonNode group, int version) => version < CompactnessSince
        && (group[StoredSessionCodec.Key.CompactModifiedAt] ?? group[StoredSessionCodec.Key.IconCollapseModifiedAt]) is not null;

    /// `held`, this split in a session of the synced fields `version`, with
    /// what this record holds of the fields added since. Such a session may
    /// still come from a build that kept them, with an edit its journal has
    /// yet to stage, so the later edit of each stays.
    public SplitGroupState Adopted(SplitGroupState held, int version) => version >= CompactnessSince ? held
        : SplitGroupState.Merged([
            new(Id, IsCompact: IsCompact, CompactModifiedAt: CompactModifiedAt?.Moment, IsCollapsedToIcons: IsCollapsedToIcons,
                IconCollapseModifiedAt: IconCollapseModifiedAt?.Moment),
            held
        ]).Single();

    #endregion

    #region Actions - Validation

    /// Throws `UnreadableSyncPayloadException` when a client would not take the split.
    public void Validate() {
        if (CustomTitle is { } title
            && (title.Length == 0 || System.Text.Encoding.UTF8.GetByteCount(title) > SyncedText.SplitTitle.Limit))
            throw new UnreadableSyncPayloadException();
        if (CustomIconSymbol is { } icon && (icon.Length == 0 || System.Text.Encoding.UTF8.GetByteCount(icon) > SyncedText.SplitIcon.Limit
            || EmojiIcon.Parse(icon) is null)) throw new UnreadableSyncPayloadException();
    }

    #endregion
}
