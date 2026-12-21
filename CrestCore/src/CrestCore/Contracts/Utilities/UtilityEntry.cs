using System.Globalization;

namespace CrestCore.Contracts;

#region Types

/// The session, Space, downloads and platform a utility surface collects from.
internal sealed record UtilityListContext(
    SessionState Session,
    SpaceState Space,
    IReadOnlyList<DownloadState> Downloads,
    DevicePlatform Platform);

#endregion

/// One collected entry before filtering, searching and sectioning. Each factory
/// populates the row and its filter/search facts so neither filtering nor search
/// switches on surface kind.
internal sealed class UtilityEntry {
    #region Static Variables

    private const CompareOptions SearchOptions =
        CompareOptions.IgnoreCase | CompareOptions.IgnoreNonSpace | CompareOptions.IgnoreWidth;

    #endregion

    #region Variables

    public UtilityListRow Row { get; private set; }
    public HistoryEntryState? History { get; }
    public string? Host { get; }
    public string? Address => DownloadPhase is null ? secondarySearchText : null;
    public DateTimeOffset Date => Row.Date;
    public ArchiveFilterGroup? ArchiveFilterGroup { get; }
    public DownloadPhase? DownloadPhase { get; }

    private readonly string primarySearchText;
    private readonly string? secondarySearchText;

    #endregion

    #region Constructors

    private UtilityEntry(UtilityListRow row, string primarySearchText, string? secondarySearchText,
        ArchiveFilterGroup? archiveFilterGroup = null, DownloadPhase? downloadPhase = null,
        HistoryEntryState? history = null, string? host = null) {
        Row = row;
        History = history;
        Host = host;
        this.primarySearchText = primarySearchText;
        this.secondarySearchText = secondarySearchText;
        ArchiveFilterGroup = archiveFilterGroup;
        DownloadPhase = downloadPhase;
    }

    #endregion

    #region Actions - Building

    public static IReadOnlyList<UtilityEntry> FromArchive(SpaceState space) {
        var counts = space.ArchivedTabs.Where(entry => entry.Closure is not null)
            .CountBy(entry => entry.Closure!.EventId).ToDictionary();
        return [.. space.ArchivedTabs.Where(entry => entry.Tab.Surface != TabSurface.StartPage).Select(entry =>
            FromArchive(entry, entry.Closure is { } closure && counts[closure.EventId] > 1
                ? new(closure.EventId, entry.Tab.Id, counts[closure.EventId]) : null))];
    }

    private static UtilityEntry FromArchive(ArchivedTabState archived, SyncedTabRestore? restoreGroup) {
        string? host = HostOf(archived.Tab.Url);
        UtilityText reasonText = new UtilityArchiveReasonText(archived.Reason);
        UtilityText subtitle = host is not null
            ? new UtilityJoinedText(TextJoinStyle.MiddleDot, [reasonText, new UtilityLiteralText(host)])
            : reasonText;
        var row = new ArchiveUtilityRow(
            archived.Tab.Id,
            archived.ArchivedAt,
            archived.Tab.DisplayTitle,
            subtitle,
            archived.Reason.Symbol,
            archived.Reason.Tone,
            new UtilityFormattedText(UtilityLabel.RestoreTab, new UtilityLiteralText(archived.Tab.DisplayTitle)),
            "arrow.uturn.backward",
            archived,
            restoreGroup,
            TileSubtitleOf(reasonText, archived.ArchivedAt),
            []);
        return new(row, archived.Tab.DisplayTitle, archived.Tab.Url, archiveFilterGroup: archived.Reason.FilterGroup, host: host);
    }

    public static UtilityEntry FromHistory(HistoryEntryState entry) {
        string? domain = HostOf(entry.Url);
        string host = domain ?? entry.Url;
        UtilityText subtitle = entry.VisitCount > 1
            ? new UtilityNamedCountText(UtilityLabel.HistoryVisits, new UtilityLiteralText(host), entry.VisitCount)
            : new UtilityLiteralText(host);
        var row = new HistoryUtilityRow(
            entry.Id,
            entry.LastVisitedAt,
            entry.Title,
            subtitle,
            new UtilityFormattedText(UtilityLabel.OpenHistoryEntry, new UtilityLiteralText(entry.Title)),
            "arrow.up.forward",
            entry,
            TileSubtitleOf(new UtilityLiteralText(host), entry.LastVisitedAt));
        return new(row, entry.Title, entry.Url, history: entry, host: domain);
    }

    public static UtilityEntry FromDownload(DownloadState download, DevicePlatform platform) {
        var presentation = DownloadRowPresentation.Of(download, platform);
        UtilityText tileSubtitle = download.Phase.IsComplete
            ? TileSubtitleOf(new UtilityByteSizeText(download.Telemetry.BytesReceived, platform.Downloads.ByteSizeStyle),
                download.CreatedAt)
            : presentation.StatusText;
        var row = new DownloadUtilityRow(download.Id, download.CreatedAt, presentation, tileSubtitle);
        return new(row, download.Filename, DownloadRowPresentation.SearchedStatusOf(download), downloadPhase: download.Phase, host: download.SourceHost);
    }

    /// A Library tile's line under its title: `lead`, then the time of day of
    /// `date`.
    private static UtilityText TileSubtitleOf(UtilityText lead, DateTimeOffset date) =>
        new UtilityJoinedText(TextJoinStyle.MiddleDot, [lead, new UtilityDateText(date, DateTextStyle.Time)]);

    #endregion

    #region Actions - Search

    /// Whether a diacritic- and case-folded search for trimmed `query` matches
    /// this entry, matching Foundation's `localizedStandardContains`.
    public bool Matches(string query) =>
        query.Length == 0 || ContainsFolded(primarySearchText, query) || ContainsFolded(secondarySearchText, query) || ContainsFolded(Host, query);

    public bool TitleContains(string value) => ContainsFolded(primarySearchText, value);

    public bool AddressContains(string value) => ContainsFolded(Address, value);

    public bool ExtensionMatches(string value) => DownloadPhase is not null
        && string.Equals(Path.GetExtension(primarySearchText).TrimStart('.'), value.TrimStart('.'), StringComparison.OrdinalIgnoreCase);

    /// A visit record joins the most recent matching archived tab. Its row
    /// keeps the record of every visit that joined it, which its menu removes,
    /// and shows the latest.
    public void IncludeVisit(HistoryEntryState visit) {
        if (Row is not ArchiveUtilityRow archived) return;
        archived = archived with { Visits = [.. archived.Visits, new(visit.Id, visit.LastVisitedAt)] };
        if (!(archived.History?.LastVisitedAt >= visit.LastVisitedAt)) {
            var latest = visit.LastVisitedAt > Date ? visit.LastVisitedAt : Date;
            archived = archived with {
                History = visit,
                Date = latest,
                TileSubtitle = TileSubtitleOf(new UtilityArchiveReasonText(archived.ArchivedTab.Reason), latest)
            };
        }
        Row = archived;
    }

    private static bool ContainsFolded(string? text, string query) =>
        !string.IsNullOrEmpty(text)
        && CultureInfo.InvariantCulture.CompareInfo.IndexOf(text, query, SearchOptions) >= 0;

    private static string? HostOf(string? url) {
        if (string.IsNullOrEmpty(url)) return null;
        if (TryFastAsciiHttpHost(url, out string? fastHost)) return fastHost;
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri)) return null;
        return uri.Host.Length > 0 ? uri.Host : null;
    }

    /// Extracts lowercase ASCII hosts from plain `http://` and `https://` URLs
    /// without allocating a `Uri`, falling back to `Uri.TryCreate` for ports,
    /// userinfo, IPv6 literals, uppercase hosts, percent escapes, or IDN.
    private static bool TryFastAsciiHttpHost(string url, out string? host) {
        host = null;
        ReadOnlySpan<char> span = url.AsSpan();
        int start;
        if (span.StartsWith("https://", StringComparison.Ordinal)) {
            start = 8;
        } else if (span.StartsWith("http://", StringComparison.Ordinal)) {
            start = 7;
        } else {
            return false;
        }
        ReadOnlySpan<char> rest = span[start..];
        int end = 0;
        while (end < rest.Length) {
            char c = rest[end];
            if (c is '/' or '?' or '#') break;
            if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c is '.' or '-')) {
                return false;
            }
            end++;
        }
        if (end == 0 || rest[0] == '.' || rest[end - 1] == '.') return false;
        host = url.Substring(start, end);
        return true;
    }

    #endregion
}
