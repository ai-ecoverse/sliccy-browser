using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// What a person chose for a split: its name, icon, tint, whether the sidebar
/// collapses it under its header, whether a sidebar that can show splits in one
/// row shows this one so, or as the device's Compact Splits says while no one
/// chose, and whether a bar collapses it to its tabs' icons,
/// each with the time it last changed so devices merge the fields independently.
/// Membership stays on the tabs, whose <see cref="TabState.SplitGroupId"/> names
/// this group.
public sealed record SplitGroupState(
    Guid Id,
    string? CustomTitle = null,
    DateTimeOffset? TitleModifiedAt = null,
    string? CustomIconSymbol = null,
    DateTimeOffset? IconModifiedAt = null,
    BrandColor? Tint = null,
    DateTimeOffset? TintModifiedAt = null,
    bool IsCollapsed = false,
    DateTimeOffset? CollapseModifiedAt = null,
    bool? IsCompact = null,
    DateTimeOffset? CompactModifiedAt = null,
    bool IsCollapsedToIcons = false,
    DateTimeOffset? IconCollapseModifiedAt = null) {
    #region Static Variables

    /// The fewest tabs a split holds, and the fewest of one split a sidebar or
    /// a window shows as a split. A shorter run keeps its membership, so a
    /// staggered sync can bring the rest, and shows as plain tabs until it does.
    public const int MinimumMembers = 2;

    /// The most tabs a split holds.
    public const int MaximumMembers = 4;

    #endregion

    #region Variables

    /// The title a split shows while no one has named it.
    [Localized]
    public string DefaultTitle => "Split View";

    public string DefaultTitleComment => "The name of split views: the title of one no one has named, and of the actions, settings and guide chapter about them.";

    /// The title a person gave the split, trimmed, or null for a split that shows
    /// <see cref="DefaultTitle"/>. A blank title, however it arrived, is none.
    [Resolved]
    public string? DisplayTitle => string.IsNullOrWhiteSpace(CustomTitle) ? null : CustomTitle.Trim();

    /// The emoji the split shows as its icon, or null when it shows none.
    [Resolved]
    public string? DisplayEmojiIcon => EmojiIcon.Parse(CustomIconSymbol)?.Emoji;

    #endregion

    #region Actions - Copies

    /// What was chosen for this split, for its copy `id`: each choice counts as
    /// made at `now`, so the copy's win over nothing older.
    internal SplitGroupState Copied(Guid id, DateTimeOffset now) =>
        SplitChoice.All.Aggregate(this with { Id = id }, (value, choice) => choice.Dated(value, now));

    #endregion

    #region Actions - Repair

    /// One metadata record per split. Repeated records merge field by field, the
    /// later clock winning; the chosen icon stays opaque to the core.
    internal static IReadOnlyList<SplitGroupState> Merged(IReadOnlyList<SplitGroupState> source) {
        var groups = new List<SplitGroupState>();
        foreach (var group in source) {
            var normalized = SplitChoice.All.Aggregate(
                group with { CustomTitle = string.IsNullOrWhiteSpace(group.CustomTitle) ? null : group.CustomTitle.Trim() },
                (value, choice) => choice.Normalized(value));
            int index = groups.FindIndex(candidate => candidate.Id == group.Id);
            if (index < 0) groups.Add(normalized);
            else groups[index] = SplitChoice.All.Aggregate(normalized, (value, choice) => choice.Merged(value, groups[index]));
        }
        return [.. groups];
    }

    #endregion
}
