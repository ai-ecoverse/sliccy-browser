namespace CrestCore.Contracts;

/// What a Space's downloads badge and Library button show, resolved from its
/// profile's downloads: unseen count, aggregate transferring progress, danger
/// tint, the Downloads destination's dynamic symbol, how many downloads there
/// are, and how many finished unseen, which the button adds to its
/// accessibility value. Matches the Mac's `Sequence+DownloadBadge` and
/// `BrowserSidebarLibraryButton`.
///
/// The Library button stacks the finished files nobody has looked at yet,
/// `StackedIds`, the latest begun on top, in place of its icon. A pause over
/// it lists `ListedIds`, nearest the button first: the stacked files, which
/// move up into the list, then the latest begun of the other downloads,
/// whatever their phase. Its badge counts only the new downloads the stack
/// does not show, `LibraryBadgeCount`, since the stack itself shows the rest.
public sealed record DownloadBadgeState(
    int TotalCount,
    int NewCount,
    int DisplayedCount,
    Guid? NewestUnacknowledgedId,
    IReadOnlyList<Guid> StackedIds,
    IReadOnlyList<Guid> ListedIds,
    int LibraryBadgeCount,
    bool IsTransferring,
    bool HasLive,
    bool NeedsAttention,
    double? Progress,
    bool UsesDangerTint,
    string FanSymbol,
    UtilityText DownloadsCountLabel,
    UtilityText UnseenAccessibilityValue) {
    #region Static Variables

    private const int MaximumDisplayedCount = 99;
    /// How many new files the Library button stacks, and how many downloads
    /// its list shows.
    private const int MaximumStackedCount = 3;
    private const int MaximumListedCount = 3;
    private const string AttentionSymbol = "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90";
    private const string LiveSymbol = "arrow.down.circle";
    private const string IdleSymbol = "arrow.down.circle.fill";

    #endregion

    #region Actions - Presentation

    /// Resolves the badge summary for one profile's newest-first downloads.
    internal static DownloadBadgeState Of(IEnumerable<DownloadState> downloads) {
        ArgumentNullException.ThrowIfNull(downloads);

        var items = downloads.DistinctBy(download => download.Id).ToList();
        var unacknowledged = items.Where(download => !download.IsAcknowledged).ToList();
        int totalCount = items.Count;
        int newCount = unacknowledged.Count;
        bool isTransferring = items.Any(download => download.Phase.IsTransferring);
        bool hasLive = items.Any(download => download.Phase.IsLive);
        bool needsAttention = items.Any(download => download.Phase.NeedsAttention);
        List<Guid> stacked = unacknowledged
            .Where(download => download.Phase.IsComplete && download.Destination is not null)
            .OrderByDescending(download => download.CreatedAt)
            .Take(MaximumStackedCount).Select(download => download.Id).ToList();
        List<Guid> listed = stacked
            .Concat(items.OrderByDescending(download => download.CreatedAt).Select(download => download.Id)
                .Where(id => !stacked.Contains(id)))
            .Take(MaximumListedCount).ToList();

        string fanSymbol = needsAttention ? AttentionSymbol : hasLive ? LiveSymbol : IdleSymbol;
        IReadOnlyList<UtilityText> unseen = newCount > 0
            ? [new UtilityCountText(UtilityLabel.NewDownloadsCount, newCount)]
            : [];

        return new(
            totalCount,
            newCount,
            Math.Min(newCount, MaximumDisplayedCount),
            unacknowledged.FirstOrDefault()?.Id,
            stacked,
            listed,
            Math.Min(newCount - stacked.Count, MaximumDisplayedCount),
            isTransferring,
            hasLive,
            needsAttention,
            AggregateProgress(items),
            UsesDangerTint: needsAttention,
            fanSymbol,
            new UtilityCountText(UtilityLabel.DownloadsCount, totalCount),
            UnseenAccessibilityValue: new UtilityJoinedText(TextJoinStyle.Comma, unseen));
    }

    /// How far the transferring downloads are together, to the nearest
    /// hundredth, or null while none transfers or any lacks a known total size.
    /// Matches `Sequence<DownloadState>.notificationProgress`.
    internal static double? AggregateProgress(IEnumerable<DownloadState> items) {
        var transferring = items.Where(download => download.Phase.IsTransferring).Select(download => download.Telemetry).ToList();
        if (transferring.Count == 0 || transferring.Any(telemetry => telemetry.TotalBytes is null)) return null;
        double total = transferring.Sum(telemetry => (double)telemetry.TotalBytes!.Value);
        if (total <= 0) return null;
        double received = transferring.Sum(telemetry => (double)telemetry.BytesReceived);
        return Math.Round(received / total * 100.0, MidpointRounding.AwayFromZero) / 100.0;
    }

    #endregion
}
