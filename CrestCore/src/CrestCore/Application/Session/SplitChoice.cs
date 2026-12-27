using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// One thing a person chooses for a split, kept with the time they last chose
/// it, so it merges on its own: of two copies of a split, the one that chose it
/// later supplies it, and a copy that never dated it loses to one that did.
internal sealed class SplitChoice {
    #region Static Variables

    public static readonly SplitChoice Title = new(StoredSessionCodec.Key.CustomTitle, StoredSessionCodec.Key.TitleModifiedAt,
        chosenAt: group => group.TitleModifiedAt,
        choose: (group, from, at) => group with { CustomTitle = from.CustomTitle, TitleModifiedAt = at },
        syncedAt: group => group.TitleModifiedAt,
        copy: (group, from) => group with { CustomTitle = from.CustomTitle, TitleModifiedAt = from.TitleModifiedAt });

    public static readonly SplitChoice Icon = new(StoredSessionCodec.Key.CustomIconSymbol, StoredSessionCodec.Key.IconModifiedAt,
        chosenAt: group => group.IconModifiedAt,
        choose: (group, from, at) => group with { CustomIconSymbol = from.CustomIconSymbol, IconModifiedAt = at },
        syncedAt: group => group.IconModifiedAt,
        copy: (group, from) => group with { CustomIconSymbol = from.CustomIconSymbol, IconModifiedAt = from.IconModifiedAt });

    public static readonly SplitChoice Tint = new(StoredSessionCodec.Key.Tint, StoredSessionCodec.Key.TintModifiedAt,
        chosenAt: group => group.TintModifiedAt,
        choose: (group, from, at) => group with { Tint = from.Tint, TintModifiedAt = at },
        syncedAt: group => group.TintModifiedAt,
        copy: (group, from) => group with { Tint = from.Tint, TintModifiedAt = from.TintModifiedAt });

    public static readonly SplitChoice Collapsed = new(StoredSessionCodec.Key.IsCollapsed, StoredSessionCodec.Key.CollapseModifiedAt,
        chosenAt: group => group.CollapseModifiedAt,
        choose: (group, from, at) => group with { IsCollapsed = from.IsCollapsed, CollapseModifiedAt = at },
        syncedAt: group => group.CollapseModifiedAt,
        copy: (group, from) => group with { IsCollapsed = from.IsCollapsed, CollapseModifiedAt = from.CollapseModifiedAt });

    public static readonly SplitChoice Compact = new(StoredSessionCodec.Key.IsCompact, StoredSessionCodec.Key.CompactModifiedAt,
        chosenAt: group => group.CompactModifiedAt,
        choose: (group, from, at) => group with { IsCompact = from.IsCompact, CompactModifiedAt = at },
        syncedAt: group => group.CompactModifiedAt,
        copy: (group, from) => group with { IsCompact = from.IsCompact, CompactModifiedAt = from.CompactModifiedAt });

    public static readonly SplitChoice CollapsedToIcons = new(StoredSessionCodec.Key.IsCollapsedToIcons, StoredSessionCodec.Key.IconCollapseModifiedAt,
        chosenAt: group => group.IconCollapseModifiedAt,
        choose: (group, from, at) => group with { IsCollapsedToIcons = from.IsCollapsedToIcons, IconCollapseModifiedAt = at },
        syncedAt: group => group.IconCollapseModifiedAt,
        copy: (group, from) => group with { IsCollapsedToIcons = from.IsCollapsedToIcons, IconCollapseModifiedAt = from.IconCollapseModifiedAt });

    public static IReadOnlyList<SplitChoice> All { get; } = [Title, Icon, Tint, Collapsed, Compact, CollapsedToIcons];

    #endregion

    #region Variables

    /// The member a stored or synced split keeps the choice under.
    public string ValueKey { get; }

    /// The member it keeps the time of the choice under.
    public string ClockKey { get; }

    private readonly Func<SplitGroupState, DateTimeOffset?> chosenAt;
    private readonly Func<SplitGroupState, SplitGroupState, DateTimeOffset?, SplitGroupState> choose;
    private readonly Func<SplitGroupPayload, SyncTime?> syncedAt;
    private readonly Func<SplitGroupPayload, SplitGroupPayload, SplitGroupPayload> copy;

    #endregion

    #region Constructors

    private SplitChoice(string valueKey, string clockKey, Func<SplitGroupState, DateTimeOffset?> chosenAt,
        Func<SplitGroupState, SplitGroupState, DateTimeOffset?, SplitGroupState> choose, Func<SplitGroupPayload, SyncTime?> syncedAt,
        Func<SplitGroupPayload, SplitGroupPayload, SplitGroupPayload> copy) {
        ValueKey = valueKey;
        ClockKey = clockKey;
        this.chosenAt = chosenAt;
        this.choose = choose;
        this.syncedAt = syncedAt;
        this.copy = copy;
    }

    #endregion

    #region Actions - Dating

    /// `group` with this choice as it stands, made at `at`.
    internal SplitGroupState Dated(SplitGroupState group, DateTimeOffset? at) => choose(group, group, at);

    /// `group` with this choice's time in the precision every device compares.
    internal SplitGroupState Normalized(SplitGroupState group) =>
        Dated(group, chosenAt(group) is { } at ? BrowserEditTimestamp.Normalize(at) : null);

    #endregion

    #region Actions - Merging

    /// `preferred`, with this choice as `other` has it when `other` made it later.
    internal SplitGroupState Merged(SplitGroupState preferred, SplitGroupState other) =>
        SyncRecordStamp.Later(Seconds(preferred), Seconds(other)) == 1 ? choose(preferred, other, chosenAt(other)) : preferred;

    /// `preferred`, with this choice as `other` has it when `other` made it later.
    internal SplitGroupPayload Merged(SplitGroupPayload preferred, SplitGroupPayload other) =>
        SyncRecordStamp.Later(syncedAt(preferred)?.ReferenceSeconds, syncedAt(other)?.ReferenceSeconds) == 1 ? copy(preferred, other) : preferred;

    private double? Seconds(SplitGroupState group) => chosenAt(group) is { } at ? StoredSessionCodec.Seconds(at) : null;

    #endregion
}
