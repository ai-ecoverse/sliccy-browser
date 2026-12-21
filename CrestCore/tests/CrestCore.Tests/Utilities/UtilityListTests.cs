using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Generator;
using CrestCore.Native;

using Xunit;

namespace CrestCore.Tests;

/// Ported from `CrestTests/BrowserUtilityListTests.swift` and
/// `CrestTests/BrowserSidebarUtilityCoordinatorTests.swift` to keep the
/// profile-ownership, removal and Space-lock boundaries tested in the core,
/// and the words its lists and downloads badge send: written by the
/// generated codec, read back as a platform reads them, in English.
public sealed class UtilityListTests {
    #region Static Variables

    private static readonly DateTimeOffset Now = new(2026, 8, 8, 12, 0, 0, TimeSpan.Zero);
    private static readonly DateTimeOffset LocalMidnight = new(2026, 8, 8, 0, 0, 0, TimeSpan.Zero);
    private static readonly StringCatalog Catalog = LoadCatalog();
    private static readonly EnglishUtilityText English = new(Catalog, TimeZoneInfo.Utc);

    #endregion

    #region Actions - Tests

    [Fact]
    public void DownloadsListDropsRemovedAndForeignProfileRowsAndReflectsLiveUpdates() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var opened = app.Send(new OpenWorkspace(WorkspaceKind.Practice, null)).OfType<WorkspaceOpened>().Single();
        var space = opened.Session.Spaces[0];
        var foreignProfile = Guid.NewGuid();
        var ownedId = Guid.NewGuid();
        var foreignId = Guid.NewGuid();

        app.Send(new BeginDownload(ownedId, space.ProfileId, "Crest.dmg", Now, IsAcknowledged: false));
        app.Send(new BeginDownload(foreignId, foreignProfile, "Other.dmg", Now, IsAcknowledged: false));
        app.Send(new RecordDownloadTransfer(ownedId, new DownloadTelemetry(400, 1000, 100, 6, IsPaused: false), 0.4));

        var answer = Assert.IsType<UtilityListSections>(app.Query(new UtilityList(opened.WorkspaceId, space.Id,
            UtilitySurface.Downloads, UtilityFilter.Everything, "", Now, LocalMidnight, LocalMidnight.AddDays(1),
            UtcOffsetMinutes: 0)));

        var row = Assert.IsType<DownloadUtilityRow>(Assert.Single(Assert.Single(answer.Sections).Rows));
        Assert.Equal(ownedId, row.Id);
        Assert.Equal(space.ProfileId, row.Presentation.Download.ProfileId);
        Assert.Equal(0.4, row.Presentation.Download.Progress);

        app.Send(new CancelDownload(ownedId, "Canceled."));
        app.Send(new RemoveDownload(ownedId));

        var afterRemoval = app.Query(new UtilityList(opened.WorkspaceId, space.Id, UtilitySurface.Downloads,
            UtilityFilter.Everything, "", Now, LocalMidnight, LocalMidnight.AddDays(1), UtcOffsetMinutes: 0));
        Assert.IsType<UtilityListEmpty>(afterRemoval);
    }

    [Fact]
    public void LockedAndDeletingSpacesYieldNoUtilityRows() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Desktop));
        var spaceId = Guid.NewGuid();
        var profileId = Guid.NewGuid();
        var otherSpaceId = Guid.NewGuid();
        var archivedTab = Archived("Archived", "https://archived.crest.test/", Now, ArchiveReason.Closed);
        var historyEntry = new HistoryEntryState(Guid.NewGuid(), "https://history.crest.test/", "History", Now, Now, 1);
        var template = app.Query(new FirstInstallSession()).Spaces[0].Settings;
        var protectedSpace = new SpaceState(
            spaceId,
            profileId,
            template with { Name = "Protected", AccessPolicy = SpaceAccessPolicy.DeviceOwnerAuthentication },
            [],
            [],
            [],
            [archivedTab],
            [historyEntry]);
        var openSpace = new SpaceState(
            otherSpaceId,
            Guid.NewGuid(),
            template with { Name = "Open", AccessPolicy = SpaceAccessPolicy.Open },
            [],
            [],
            [],
            [archivedTab],
            [historyEntry]);
        var seed = new SessionState([protectedSpace, openSpace], otherSpaceId, null, [], AppPreferences.Default);
        var opened = app.Send(new OpenWorkspace(WorkspaceKind.Persistent, seed)).OfType<WorkspaceOpened>().Single();
        app.Send(new BeginDownload(Guid.NewGuid(), profileId, "Secret.dmg", Now, IsAcknowledged: false));

        foreach (var surface in UtilitySurface.All) {
            var lockedAnswer = app.Query(new UtilityList(opened.WorkspaceId, spaceId, surface,
                UtilityFilter.Everything, "", Now, LocalMidnight, LocalMidnight.AddDays(1), UtcOffsetMinutes: 0));
            Assert.IsType<UtilityListEmpty>(lockedAnswer);
        }

        var windowId = Guid.NewGuid();
        app.Send(new OpenWindow(windowId, opened.WorkspaceId, Saved: false, CopyingWindowId: null, ShowingSpaceId: otherSpaceId,
            ShowingTabs: [], RestoresTabs: false));
        app.Send(new BeginDeletingSpace(opened.WorkspaceId, windowId, otherSpaceId, Guid.NewGuid()));

        foreach (var surface in UtilitySurface.All) {
            var deletingAnswer = app.Query(new UtilityList(opened.WorkspaceId, otherSpaceId, surface,
                UtilityFilter.Everything, "", Now, LocalMidnight, LocalMidnight.AddDays(1), UtcOffsetMinutes: 0));
            Assert.IsType<UtilityListEmpty>(deletingAnswer);
        }
    }

    /// Rows within the past week are headed Today, Yesterday and then by each
    /// day's name, and older rows Last Week, each with its day beside it: the
    /// day for a day, the day its week began for a week.
    [Fact]
    public void RecentSectionsAreHeadedByDayNamesAndLastWeek() {
        var (app, workspace, space) = Seeded(DevicePlatform.Desktop, [], [
            Visit("today", Now),
            Visit("yesterday", Now.AddDays(-1)),
            Visit("three-days", Now.AddDays(-3)),
            Visit("eight-days", Now.AddDays(-8))
        ]);
        using var disposal = app;

        var answer = Sections(Read(app, workspace, space, UtilitySurface.History));

        Assert.Equal([("Today", "Aug 8"), ("Yesterday", "Aug 7"), ("Wednesday", "Aug 5"), ("Last Week", "Aug 1")],
            answer.Sections.Select(section => (English.Read(section.Title), English.Read(section.Caption))));
    }

    /// A month's heading names that month, with its year beside it, in the
    /// person's calendar whether today's offset from UTC is the month's own or
    /// not: here a March visit read in May's daylight time, and an October
    /// visit read in December's standard time.
    [Fact]
    public void AMonthHeadingNamesItsMonthOnEitherSideOfADaylightSavingChange() {
        var chicago = new EnglishUtilityText(Catalog, TimeZoneInfo.FindSystemTimeZoneById("America/Chicago"));
        var (app, workspace, space) = Seeded(DevicePlatform.Desktop, [], [
            Visit("march-first", new DateTimeOffset(2026, 3, 1, 0, 30, 0, TimeSpan.FromHours(-6))),
            Visit("october-last", new DateTimeOffset(2026, 10, 31, 22, 0, 0, TimeSpan.FromHours(-5)))
        ]);
        using var disposal = app;

        var inMay = Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.History, "march-first",
            now: new DateTimeOffset(2026, 5, 20, 12, 0, 0, TimeSpan.FromHours(-5)), utcOffsetMinutes: -300)).Sections);
        var inDecember = Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.History, "october-last",
            now: new DateTimeOffset(2026, 12, 15, 12, 0, 0, TimeSpan.FromHours(-6)), utcOffsetMinutes: -360)).Sections);

        Assert.Equal(("March", "2026"), (chicago.Read(inMay.Title), chicago.Read(inMay.Caption)));
        Assert.Equal(("October", "2026"), (chicago.Read(inDecember.Title), chicago.Read(inDecember.Caption)));
    }

    /// The Library lists a Space's archived tabs, its history and its
    /// downloads together, newest first, and combines an archived page and
    /// its visit at the more recent time while keeping both records.
    [Fact]
    public void TheLibraryListsArchiveHistoryAndDownloadsOnceEach() {
        var profileId = Guid.NewGuid();
        var (app, workspace, space) = Seeded(DevicePlatform.Desktop, [
            Archived("Closed Page", "https://closed.example/", Now.AddMinutes(-5), ArchiveReason.Closed)
        ], [
            Visit("closed", Now.AddMinutes(-1)),
            Visit("visited", Now.AddMinutes(-3))
        ], profileId);
        using var disposal = app;
        app.Send(new BeginDownload(Guid.NewGuid(), profileId, "Crest.dmg", Now.AddMinutes(-2), IsAcknowledged: false));

        var rows = Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.Library)).Sections).Rows;

        Assert.Equal([typeof(ArchiveUtilityRow), typeof(DownloadUtilityRow), typeof(HistoryUtilityRow)],
            rows.Select(row => row.GetType()));
        Assert.Equal("Open visited", English.Read(Assert.IsType<HistoryUtilityRow>(rows[2]).AccessibilityLabel));
    }

    [Fact]
    public void ClearingTheReviewedViewKeepsUnmatchedRecordsAndRunningDownloads() {
        var profile = Guid.NewGuid();
        var (app, workspace, space) = Seeded(DevicePlatform.Desktop, [
            Archived("A", "https://closed.example/#section", Now.AddDays(-2), ArchiveReason.Closed)
        ], [Visit("closed", Now), Visit("other", Now) with { Title = "closed.example" }, Visit("closed", Now.AddDays(-3))],
            profile);
        using var disposal = app;
        var file = Guid.NewGuid();
        app.Send(new BeginDownload(file, profile, "a.pdf", Now, false));
        app.Send(new AssessDownloadRisk(file, new DownloadRiskAssessment("a.pdf", []), "closed.example"));
        app.Send(new FinishDownload(file, 14));
        app.Send(new BeginDownload(Guid.NewGuid(), profile, "b.pdf", Now, false));
        LibraryChip host = new(LibraryField.Website, null, "closed.example", false, null, null);
        var all = Sections(Read(app, workspace, space, UtilitySurface.Library, chips: [host]));
        Assert.Single(all.Selection.Downloads);
        var outdated = all.Selection with {
            Downloads = [new LibraryRecord(file, Now.AddMinutes(-1))]
        };
        app.Send(new ClearLibrary(workspace, space, UtilitySurface.Downloads, outdated));
        Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.Downloads)).Selection.Downloads);
        app.Send(new ClearLibrary(workspace, space, UtilitySurface.Downloads, all.Selection));
        Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.Downloads)).Sections.Single().Rows);
        LibraryChip today = new(LibraryField.Date, UtilityFilter.RecentToday, "", false, null, null);
        var recent = Sections(Read(app, workspace, space, UtilitySurface.Library, chips: [host, today]));
        Assert.Single(recent.Selection.History);
        Assert.Empty(recent.Selection.Archive);
        var paired = Sections(Read(app, workspace, space, UtilitySurface.Library, chips: [host]));
        var pairedRow = Assert.IsType<ArchiveUtilityRow>(Assert.Single(Assert.Single(paired.Sections).Rows));
        Assert.Equal(Now, pairedRow.History?.LastVisitedAt);
        Assert.Equal(2, pairedRow.Visits.Count);
        Assert.Equal(2, paired.Selection.History.Count);
        Assert.Single(paired.Selection.Archive);
        app.Send(new ClearLibrary(workspace, space, UtilitySurface.Library, recent.Selection));
        var earlier = Sections(Read(app, workspace, space, UtilitySurface.Library, chips: [host]));
        Assert.Equal(Now.AddDays(-3),
            Assert.IsType<ArchiveUtilityRow>(Assert.Single(Assert.Single(earlier.Sections).Rows)).History?.LastVisitedAt);
        app.Send(new ClearLibrary(workspace, space, UtilitySurface.Library, earlier.Selection));
        var remaining = Sections(Read(app, workspace, space, UtilitySurface.Library));
        Assert.Empty(remaining.Selection.Archive);
        Assert.Equal("https://other.example/", remaining.Sections.SelectMany(section => section.Rows)
            .OfType<HistoryUtilityRow>().Single().HistoryEntry.Url);
    }

    /// A history row gives its host, and how often it was visited once that is
    /// more than once; an archived tab's row gives why it was archived and
    /// from which host, when its address has one.
    [Fact]
    public void HistoryAndArchiveRowsSayWhereTheyCameFrom() {
        var (app, workspace, space) = Seeded(DevicePlatform.Desktop, [
            Archived("With Host", "https://archived.crest.test/docs", Now, ArchiveReason.Closed),
            Archived("Without Host", "about:blank", Now.AddMinutes(-1), ArchiveReason.AutoCleanup)
        ], [
            new HistoryEntryState(Guid.NewGuid(), "https://single.example/page", "Single Page", Now, Now, 1),
            new HistoryEntryState(Guid.NewGuid(), "https://repeat.example/home", "Repeat Page", Now.AddMinutes(-9),
                Now.AddMinutes(-1), 3)
        ]);
        using var disposal = app;

        var history = Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.History)).Sections).Rows
            .Cast<HistoryUtilityRow>().ToList();
        var archive = Assert.Single(Sections(Read(app, workspace, space, UtilitySurface.Archive)).Sections).Rows
            .Cast<ArchiveUtilityRow>().ToList();

        Assert.Equal([("single.example", "Open Single Page"), ("repeat.example · 3 visits", "Open Repeat Page")],
            history.Select(row => (English.Read(row.Subtitle), English.Read(row.AccessibilityLabel))));
        Assert.Equal([("Closed · archived.crest.test", "Restore With Host"), ("Automatically cleaned", "Restore Without Host")],
            archive.Select(row => (English.Read(row.Subtitle), English.Read(row.AccessibilityLabel))));
    }

    /// An empty list says what its surface lists, a filter that leaves nothing
    /// says so, and a search that matches nothing names the search.
    [Fact]
    public void AnEmptyListSaysWhyItIsEmpty() {
        var (app, workspace, space) = Seeded(DevicePlatform.Desktop, [], []);
        using var disposal = app;

        var empty = Empty(Read(app, workspace, space, UtilitySurface.Archive));
        var filtered = Empty(Read(app, workspace, space, UtilitySurface.Archive, filter: UtilityFilter.ArchiveSynced));
        var searched = Empty(Read(app, workspace, space, UtilitySurface.Archive, "  missing "));

        Assert.Equal(("archivebox", "No Archived Tabs", "Closed and automatically cleaned tabs from this Space appear here."),
            (empty.Symbol, English.Read(empty.Title), English.Read(empty.Description)));
        Assert.Equal(("No Archived Tabs", "No items match the selected filter."),
            (English.Read(filtered.Title), English.Read(filtered.Description)));
        Assert.Equal(("magnifyingglass", "No Results", "No archived tabs in this Space match “missing”."),
            (searched.Symbol, English.Read(searched.Title), English.Read(searched.Description)));
    }

    /// A transfer's row gives its size of the whole and how far it is, its
    /// rate and the time it still needs, in the platform's units of size,
    /// and speaks each in its accessibility summary.
    [Fact]
    public void ADownloadRowGivesItsSizeRateTimeRemainingAndPercentage() {
        var windows = DownloadRow(DevicePlatform.Windows,
            new DownloadTelemetry(1_536 * 1024, 5 * 1024 * 1024, 512 * 1024, 90, IsPaused: false));
        var mac = DownloadRow(DevicePlatform.Desktop, new DownloadTelemetry(1_500_000, 5_000_000, 512_000, 90, IsPaused: false));

        Assert.Equal(("Downloading…", "1.5 MB of 5 MB · 30%", "512 KB/s · 1 min, 30 sec remaining"),
            (English.Read(windows.StatusText), English.Read(windows.PrimaryText), English.Read(windows.SecondaryText!)));
        Assert.Equal("Downloading…, 1.5 MB of 5 MB, 30%, 512 KB per second, 1 min, 30 sec remaining",
            English.Read(windows.AccessibilitySummary));
        Assert.Equal(("1.5 MB of 5 MB · 30%", "512 KB/s · 1 min, 30 sec remaining"),
            (English.Read(mac.PrimaryText), English.Read(mac.SecondaryText!)));
    }

    /// The badge counts a Space's downloads, in the catalog's singular for
    /// one, and the downloads that finished unseen, which the Library
    /// button's value adds.
    [Fact]
    public void TheDownloadsBadgeCountsNoneOneAndThreeDownloads() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var opened = app.Send(new OpenWorkspace(WorkspaceKind.Practice, null)).OfType<WorkspaceOpened>().Single();
        var profileId = opened.Session.Spaces[0].ProfileId;
        var counted = new List<(string Count, string Unseen)>();

        foreach (int total in new[] { 0, 1, 3 }) {
            while (app.Query(new DownloadBadge(profileId)).TotalCount < total) {
                app.Send(new BeginDownload(Guid.NewGuid(), profileId, "File.pdf", Now, IsAcknowledged: false));
            }
            var badge = RoundTrip(app.Query(new DownloadBadge(profileId)), ContractCodec.WriteDownloadBadgeState,
                ContractCodec.ReadDownloadBadgeState);
            counted.Add((English.Read(badge.DownloadsCountLabel), English.Read(badge.UnseenAccessibilityValue)));
        }

        Assert.Equal([
            ("0 downloads", ""),
            ("1 download", "1 new download"),
            ("3 downloads", "3 new downloads")
        ], counted);
    }

    #endregion

    #region Actions - Fixtures

    private static (CrestApp App, Guid WorkspaceId, Guid SpaceId) Seeded(DevicePlatform platform,
        IReadOnlyList<ArchivedTabState> archived, IReadOnlyList<HistoryEntryState> history, Guid? profileId = null) {
        var app = new CrestApp(new AppConfiguration(null, platform));
        var spaceId = Guid.NewGuid();
        var template = app.Query(new FirstInstallSession()).Spaces[0].Settings;
        var space = new SpaceState(spaceId, profileId ?? Guid.NewGuid(), template, [], [], [], archived, history);
        var seed = new SessionState([space], spaceId, null, [], AppPreferences.Default);
        var opened = app.Send(new OpenWorkspace(WorkspaceKind.Persistent, seed)).OfType<WorkspaceOpened>().Single();
        return (app, opened.WorkspaceId, spaceId);
    }

    private static ArchivedTabState Archived(string title, string url, DateTimeOffset archivedAt, ArchiveReason reason) => new(
        new TabState(Guid.NewGuid(), title, url, null, null, "globe", null, null, null, TabPlacement.Current, null, null,
            archivedAt, null, null, null, false),
        archivedAt,
        reason);

    private static HistoryEntryState Visit(string name, DateTimeOffset at) =>
        new(Guid.NewGuid(), $"https://{name}.example/", name, at, at, 1);

    /// The presentation of a row for a download in transfer with
    /// `telemetry`, 30% of the way, as the Downloads list on `platform` sends it.
    private static DownloadRowPresentation DownloadRow(DevicePlatform platform, DownloadTelemetry telemetry) {
        using var app = new CrestApp(new AppConfiguration(null, platform));
        var opened = app.Send(new OpenWorkspace(WorkspaceKind.Practice, null)).OfType<WorkspaceOpened>().Single();
        var space = opened.Session.Spaces[0];
        var downloadId = Guid.NewGuid();
        app.Send(new BeginDownload(downloadId, space.ProfileId, "Crest-Setup.exe", Now, IsAcknowledged: false));
        app.Send(new SetDownloadDestination(downloadId, Path.Combine(Path.GetTempPath(), "Crest-Setup.exe"), "Crest-Setup.exe"));
        app.Send(new RecordDownloadTransfer(downloadId, telemetry, Progress: 0.3));
        var answer = Sections(Read(app, opened.WorkspaceId, space.Id, UtilitySurface.Downloads));
        return Assert.IsType<DownloadUtilityRow>(Assert.Single(Assert.Single(answer.Sections).Rows)).Presentation;
    }

    /// The list's answer for `surface`, written with the generated codec and
    /// read back as a platform receives it. The person's calendar is UTC
    /// unless `now` and `utcOffsetMinutes` say otherwise.
    private static UtilityListAnswer Read(CrestApp app, Guid workspaceId, Guid spaceId, UtilitySurface surface,
        string search = "", UtilityFilter? filter = null, DateTimeOffset? now = null, int utcOffsetMinutes = 0,
        IReadOnlyList<LibraryChip>? chips = null) {
        var offset = TimeSpan.FromMinutes(utcOffsetMinutes);
        var localNow = (now ?? Now).ToOffset(offset);
        var localMidnight = new DateTimeOffset(localNow.Year, localNow.Month, localNow.Day, 0, 0, 0, offset);
        var answer = app.Query(new UtilityList(workspaceId, spaceId, surface, filter ?? UtilityFilter.Everything, search,
            localNow, localMidnight, localMidnight.AddDays(1), utcOffsetMinutes, chips));
        return RoundTrip(answer, ContractCodec.WriteUtilityListAnswer, ContractCodec.ReadUtilityListAnswer);
    }

    private static UtilityListSections Sections(UtilityListAnswer answer) => Assert.IsType<UtilityListSections>(answer);

    private static UtilityListEmpty Empty(UtilityListAnswer answer) => Assert.IsType<UtilityListEmpty>(answer);

    private static T RoundTrip<T>(T value, Action<WireWriter, T> write, Func<WireReader, T> read) {
        var reader = new WireReader(AppClient.Encode(writer => write(writer, value)));
        var decoded = read(reader);
        reader.EnsureEnd();
        return decoded;
    }

    private static StringCatalog LoadCatalog() {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null && !File.Exists(CatalogIn(directory))) {
            directory = directory.Parent;
        }
        return StringCatalog.Load(CatalogIn(directory
            ?? throw new DirectoryNotFoundException("No directory above the tests holds the String Catalog.")));
    }

    private static string CatalogIn(DirectoryInfo directory) =>
        Path.Combine(directory.FullName, "CrestShared", "Resources", "Localizable.xcstrings");

    #endregion
}
