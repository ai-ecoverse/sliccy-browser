using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using CrestCore.Tests.Session;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

/// What the pages' documents play, as the core keeps and publishes it: only
/// the document a page shows is heard, a card the person hid stays hidden
/// until the page plays again, and nothing a locked Space or a private window
/// plays is ever published.
public sealed class MediaSessionTests {
    #region Actions - Documents

    [Fact]
    public void OnlyNewReportsOfTheDocumentThePageShowsAreHeard() {
        var (app, engine, _, page, _, _, _, _) = LivePage();
        using var disposal = app;
        var document = Commit(app, engine, page, "https://song.example/");
        var playing = Playing(page, document, 2, "https://song.example/");
        Assert.Equal((page, "Song", TabStatusKind.Playing), Shown(app.Send(playing with { Title = " Song " })));

        Assert.Empty(Media(app.Send(playing with { Title = "Again" })));
        Assert.Empty(Media(app.Send(playing with { Sequence = 3, Document = "other" })));
        Assert.Empty(Media(app.Send(playing with { Sequence = 3, Location = "https://other.example/" })));

        // A move within the document keeps its session, under its new address.
        app.Report(engine, new NavigationCommitted(page, "https://song.example/#next", SameDocument: true));
        Assert.Empty(Media(app.Drain()));
        Assert.Equal((page, "Next", TabStatusKind.Muted),
            Shown(app.Send(playing with { Sequence = 3, Location = "https://song.example/#next", Title = "Next", Muted = true })));

        // A navigation that never replaces the document, such as a download, leaves it playing and heard.
        app.Report(engine, new NavigationStarted(page, "https://news.example/", SameDocument: false));
        Assert.Empty(Media(app.Drain()));
        Assert.Equal((page, "Next", TabStatusKind.Playing),
            Shown(app.Send(playing with { Sequence = 4, Location = "https://song.example/#next", Title = "Next" })));

        // It stops being heard once another document takes its place.
        app.Report(engine, new NavigationCommitted(page, "https://news.example/", SameDocument: false));
        Assert.Empty(Assert.Single(Media(app.Drain())).Sessions);
        Assert.Empty(Media(app.Send(playing with { Sequence = 5, Location = "https://news.example/" })));
        var next = Commit(app, engine, page, "https://news.example/");
        Assert.NotEqual(document, next);
        // Scripts of both sites can read theirs, so neither names the tab's page.
        Assert.All([document, next], identity => Assert.DoesNotContain($"{page:N}", identity));
        Assert.Empty(Media(app.Send(playing with { Sequence = 5, Location = "https://news.example/" })));
        Assert.Equal((page, null, TabStatusKind.Playing), Shown(app.Send(Playing(page, next, 1, "https://news.example/"))));

        // An engine's own error page takes the document's place without a commit.
        app.Report(engine, new NavigationStarted(page, "https://gone.example/", SameDocument: false));
        app.Report(engine, new NavigationFailed(page, new(NavigationError.CannotFindServer, "https://gone.example/", ReplacedDocument: true, "net", -105)));
        Assert.Empty(Assert.Single(Media(app.Drain())).Sessions);
        next = Commit(app, engine, page, "https://news.example/");
        app.Send(Playing(page, next, 1, "https://news.example/"));

        // A page that goes takes its session with it.
        Assert.Empty(Assert.Single(Media(app.Send(new ReleasePage(page, KeepsState: false)))).Sessions);
    }

    [Fact]
    public void OnlyMediaAPersonCanControlIsShownAndAHiddenCardReturnsWhenItPlaysAgain() {
        var (app, engine, _, page, _, _, _, _) = LivePage();
        using var disposal = app;
        const string Address = "https://song.example/";
        var document = Commit(app, engine, page, Address);
        var report = Playing(page, document, 1, Address);
        Assert.Empty(Media(app.Send(report with { Actions = [MediaSessionAction.NextTrack] })));
        Assert.NotEmpty(Media(app.Send(report with { Sequence = 2 })));

        // A muted page may lose its controls and keeps its card.
        Assert.Equal((page, null, TabStatusKind.Muted), Shown(app.Send(report with { Sequence = 3, Muted = true, Actions = [] })));

        Assert.True(Session(app.Send(new HideMediaSession(page, document))).IsHidden);
        Assert.True(Session(app.Send(report with { Sequence = 4, Title = "Later" })).IsHidden);
        Assert.True(Session(app.Send(report with { Sequence = 5, Playback = MediaPlaybackState.Paused })).IsHidden);
        Assert.False(Session(app.Send(report with { Sequence = 6 })).IsHidden);

        // The page's next document starts with a card of its own.
        app.Send(new HideMediaSession(page, document));
        var next = Commit(app, engine, page, "https://song.example/next");
        Assert.Empty(Media(app.Send(new HideMediaSession(page, document))));
        Assert.False(Session(app.Send(Playing(page, next, 1, "https://song.example/next"))).IsHidden);
    }

    #endregion

    #region Actions - Now Playing

    [Fact]
    public void SessionsKeepTheOrderTheyWereShownInAndTheLatestHeardOneOwnsNowPlaying() {
        var (app, engine, _, first, workspace, window, space, _) = LivePage();
        using var disposal = app;
        var (_, second) = LiveTab(app, engine, workspace, window, space);
        const string Address = "https://song.example/";
        var one = Playing(first, Commit(app, engine, first, Address), 1, Address);
        var two = Playing(second, Commit(app, engine, second, Address), 1, Address);
        app.Send(one);
        Assert.Equal((second, first, second), Order(app.Send(two)));
        Assert.Equal((first, first, second), Order(app.Send(two with { Sequence = 2, Audible = false })));
        Assert.Equal((second, first, second), Order(app.Send(one with { Sequence = 2, Playback = MediaPlaybackState.Paused })));

        // A session that comes back takes its own place again.
        app.Send(one with { Sequence = 3, Active = false });
        Assert.Equal((first, first, second), Order(app.Send(one with { Sequence = 4 })));

        static (Guid? Owner, Guid First, Guid Second) Order(IReadOnlyList<Change> changes) {
            var media = Assert.Single(Media(changes));
            Assert.Equal(2, media.Sessions.Count);
            return (media.NowPlayingPageId, media.Sessions[0].PageId, media.Sessions[1].PageId);
        }
    }

    #endregion

    #region Actions - Privacy

    [Fact]
    public void ASpaceThatLocksTakesItsSessionsInTheSameBatchAndUnlockingReturnsThem() {
        var session = GuardedSession(withOpenSecondSpace: true);
        var guarded = Identity(session);
        var (app, engine, _, workspace, window) = PageHost(session);
        using var disposal = app;
        Unlock(app.Send, workspace, guarded.Space);
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, guarded.Space, TabId(session["spaces"]![0]!, 0), window));
        app.Report(engine, new PageCreated(page));
        const string Address = "https://secret.example/";
        var report = Playing(page, Commit(app, engine, page, Address), 1, Address);
        Assert.Single(Assert.Single(Media(app.Send(report))).Sessions);

        var locked = Assert.Single(Media(app.Send(new LockSpace(guarded.Space))));
        Assert.Empty(locked.Sessions);
        Assert.Null(locked.NowPlayingPageId);
        Assert.Empty(Media(app.Send(report with { Sequence = 2, Title = "Secret" })));
        Assert.DoesNotContain(app.Query(new CatchUp()).Changes, change => change is MediaSessionsChanged);

        var attempt = Guid.NewGuid();
        app.Send(new BeginUnlockingSpace(workspace, guarded.Space, attempt));
        Assert.Equal((page, "Secret", TabStatusKind.Playing),
            Shown(app.Send(new FinishUnlockingSpace(guarded.Space, attempt, Authenticated: true))));

        // A window that opens later hears of what plays already.
        Assert.Equal(page, Session(app.Query(new CatchUp()).Changes).PageId);
    }

    /// A lock turned on elsewhere arrives in a merge, outside any turn, and
    /// nothing hears of the sessions again even while the merge still saves.
    [Fact]
    public async Task ASpaceACloudMergeLocksTakesItsSessionsInTheSameBatch() {
        var session = OneSpaceSession();
        var space = SpaceId(session["spaces"]![0]!);
        using var files = new StorageDirectory();
        using var device = StoredSyncing(files, new JsonObject { ["session"] = Canonical(session) });
        var app = device.App;
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: true), _ => { });
        var (page, window) = (Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenWindow(window, device.Workspace, Saved: false, null, null, [], RestoresTabs: true));
        app.Send(new OpenPage(page, device.Workspace, space, TabId(session["spaces"]![0]!, 0), window));
        app.Report(engine, new PageCreated(page));
        const string Address = "https://secret.example/";
        Assert.Single(Assert.Single(Media(app.Send(Playing(page, Commit(app, engine, page, Address), 1, Address)))).Sessions);

        device.Sync.Flush();
        var record = new JournalUnderTest(device.Sync.Snapshot).Record(SyncRecordKind.Space, space)!;
        var locking = new MergeSyncRecords([Cloud(Edited(record, 10_000, Fixed(9_003), value => {
            value["accessPolicy"] = "deviceOwnerAuthentication";
            value["accessPolicyModifiedAt"] = 1_800_000_000;
        }))]);
        Task merging;
        using (var holding = SqliteConnection.Open(files.InLibrary(LibraryFile.Spaces), Sqlite.OpenReadWrite)) {
            // The file stays locked, so the merge waits to save once it published the lock.
            holding.Execute("BEGIN IMMEDIATE");
            using var refusals = new DeviceRefusals();
            merging = Task.Run(() => app.Send(locking));
            bool locked = false;
            // A merge that ended without its lock was refused, so there is nothing more to wait for.
            SpinWait.SpinUntil(() => (locked = device.Session.IsLocked(device.Session.Current.Spaces[0])) || merging.IsCompleted, TimeSpan.FromSeconds(10));
            Assert.True(locked, $"The merge never locked the Space. It is {merging.Status}. {refusals} {merging.Exception?.InnerException}");
            Assert.DoesNotContain(app.Query(new CatchUp()).Changes, change => change is MediaSessionsChanged);
            var batch = app.Drain();
            Assert.Contains(batch, change => change is SpaceAvailabilityChanged { IsLocked: true });
            Assert.Empty(Assert.Single(Media(batch)).Sessions);
            Assert.False(merging.IsCompleted, "The merge saved before the batch was drained.");
            holding.Execute("COMMIT");
        }

        await merging;
        Assert.Empty(Media(app.Drain()));
    }

    [Theory]
    [InlineData(true, false)]
    [InlineData(false, true)]
    public void APrivateWindowsPageAndAPageNoTabOwnsPublishNothing(bool isPrivate, bool isTransient) {
        var (app, engine, page, _) = NavigatingPage(SavedSession().Document["session"]!, isPrivate ? WorkspaceKind.Private : null,
            isTransient);
        using var disposal = app;
        const string Address = "https://song.example/";
        Assert.Empty(Media(app.Send(Playing(page, Commit(app, engine, page, Address), 1, Address))));
        Assert.Empty(Media(app.Drain()));
    }

    #endregion

    #region Actions - Fixtures

    /// Commits a new document at `url` and answers the identity the core gave it.
    private static string Commit(CrestApp app, Engine engine, Guid page, string url) {
        app.Report(engine, new NavigationCommitted(page, url, SameDocument: false));
        return Assert.IsType<string>(app.Drain().OfType<PageChanged>().Last(change => change.Page.Id == page).Page.MediaDocument);
    }

    private static ReportMediaSession Playing(Guid page, string document, long sequence, string location) => new(page, document, sequence,
        location, Active: true, Title: null, Artist: null, Album: null, MediaPlaybackState.Playing, Audible: true, Muted: false,
        [MediaSessionAction.Pause]);

    private static IReadOnlyList<MediaSessionsChanged> Media(IReadOnlyList<Change> changes) => [.. changes.OfType<MediaSessionsChanged>()];

    private static MediaSessionState Session(IReadOnlyList<Change> changes) => Assert.Single(Assert.Single(Media(changes)).Sessions);

    private static (Guid Page, string? Title, TabStatusKind? Status) Shown(IReadOnlyList<Change> changes) {
        var session = Session(changes);
        return (session.PageId, session.Title, session.Status);
    }

    #endregion
}
