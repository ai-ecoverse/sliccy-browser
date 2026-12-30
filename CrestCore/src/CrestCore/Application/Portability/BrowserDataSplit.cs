using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

using Key = CrestCore.Application.BrowserDataFile.Key;

namespace CrestCore.Application;

/// What a person chose for a split, as a Crest browser-data file keeps it. A
/// file from before splits collapsed reads as an expanded split, one from
/// before splits chose their own compactness as a split that follows the
/// device, and one from before bars
/// collapsed splits as a split shown whole there.
internal sealed record BrowserDataSplit(Guid Id, string? CustomTitle, DateTimeOffset? TitleModifiedAt, string? CustomIconSymbol,
    DateTimeOffset? IconModifiedAt, BrandColor? Tint, DateTimeOffset? TintModifiedAt, bool IsCollapsed,
    DateTimeOffset? CollapseModifiedAt, bool? IsCompact, DateTimeOffset? CompactModifiedAt, bool IsCollapsedToIcons,
    DateTimeOffset? IconCollapseModifiedAt) {
    #region Actions - Reading

    public static BrowserDataSplit Read(BrowserDataValue value) => new(value.Identity(Key.Id), value.OptionalText(Key.CustomTitle),
        value.OptionalDate(Key.TitleModifiedAt), value.OptionalText(Key.CustomIconSymbol), value.OptionalDate(Key.IconModifiedAt),
        value.OptionalColor(Key.Tint), value.OptionalDate(Key.TintModifiedAt), value.OptionalFlag(Key.IsCollapsed) ?? false,
        value.OptionalDate(Key.CollapseModifiedAt), value.OptionalFlag(Key.IsCompact), value.OptionalDate(Key.CompactModifiedAt),
        value.OptionalFlag(Key.IsCollapsedToIcons) ?? false, value.OptionalDate(Key.IconCollapseModifiedAt));

    /// The split a Space keeps, with its new identity: a blank title is none,
    /// the icon is spelled as an emoji icon, and each edit time is whole
    /// milliseconds. Throws `ArchiveInvalid` for a title or icon a Space would
    /// not keep, or an icon that is no emoji.
    public SplitGroupState Materialize(Guid id) {
        if (CustomTitle is not null && !ImportText.IsKept(CustomTitle, BrowserTab.MaximumTitleLength)) throw BrowserDataValue.Invalid();
        string? icon = null;
        if (CustomIconSymbol is not null) {
            if (!ImportText.IsKept(CustomIconSymbol, ImportText.MaximumSymbol)) throw BrowserDataValue.Invalid();
            icon = EmojiIcon.Parse(CustomIconSymbol)?.Symbol ?? throw BrowserDataValue.Invalid();
        }
        string? title = string.IsNullOrWhiteSpace(CustomTitle) ? null : CustomTitle.Trim();
        return new(id, title, WholeMilliseconds(TitleModifiedAt), icon, WholeMilliseconds(IconModifiedAt), Tint,
            WholeMilliseconds(TintModifiedAt), IsCollapsed, WholeMilliseconds(CollapseModifiedAt), IsCompact,
            WholeMilliseconds(CompactModifiedAt), IsCollapsedToIcons, WholeMilliseconds(IconCollapseModifiedAt));
    }

    private static DateTimeOffset? WholeMilliseconds(DateTimeOffset? date) =>
        date is { } value ? ImportDate.FromUnixMilliseconds(Math.Round(ImportDate.UnixMilliseconds(value), MidpointRounding.AwayFromZero))
            : null;

    #endregion

    #region Actions - Writing

    public static BrowserDataSplit From(SplitGroupState split) {
        ArgumentNullException.ThrowIfNull(split);
        return new(split.Id, split.CustomTitle, split.TitleModifiedAt, split.CustomIconSymbol, split.IconModifiedAt, split.Tint,
            split.TintModifiedAt, split.IsCollapsed, split.CollapseModifiedAt, split.IsCompact, split.CompactModifiedAt,
            split.IsCollapsedToIcons, split.IconCollapseModifiedAt);
    }

    public JsonObject Write() {
        var value = new JsonObject { [Key.Id] = BrowserDataFile.Identity(Id) };
        if (CustomTitle is not null) value[Key.CustomTitle] = CustomTitle;
        if (TitleModifiedAt is { } title) value[Key.TitleModifiedAt] = ImportDate.UnixMilliseconds(title);
        if (CustomIconSymbol is not null) value[Key.CustomIconSymbol] = CustomIconSymbol;
        if (IconModifiedAt is { } icon) value[Key.IconModifiedAt] = ImportDate.UnixMilliseconds(icon);
        if (Tint is { } tint) value[Key.Tint] = BrowserDataFile.Color(tint);
        if (TintModifiedAt is { } tinted) value[Key.TintModifiedAt] = ImportDate.UnixMilliseconds(tinted);
        if (IsCollapsed) value[Key.IsCollapsed] = true;
        if (CollapseModifiedAt is { } collapsed) value[Key.CollapseModifiedAt] = ImportDate.UnixMilliseconds(collapsed);
        if (IsCompact is { } compact) value[Key.IsCompact] = compact;
        if (CompactModifiedAt is { } compacted) value[Key.CompactModifiedAt] = ImportDate.UnixMilliseconds(compacted);
        if (IsCollapsedToIcons) value[Key.IsCollapsedToIcons] = true;
        if (IconCollapseModifiedAt is { } iconCollapsed) value[Key.IconCollapseModifiedAt] = ImportDate.UnixMilliseconds(iconCollapsed);
        return value;
    }

    #endregion
}
