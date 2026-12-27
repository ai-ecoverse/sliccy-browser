using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// What the core records from a page's navigations: the address on the tab
/// that owns the page as each document commits, then one record per document,
/// on that tab and in its Space's history, once it finishes, and nothing for a
/// failure, a locked Space or a move that stays on the page.
public sealed class NavigationRecordingTests {
    private static IReadOnlyList<HistoryEntryState> History(NativeSessionAuthority authority) => authority.Current.Spaces[0].History;

    [Fact]
    public void ATabTakesItsPagesAddressAtCommitAndRecordsEachDocumentOnceWhenItFinishes() {
        var session = SavedSession().Document["session"]!;
        var (app, engine, page, workspace) = NavigatingPage(session);
        var authority = app.Workspace(workspace);
        using var disposal = app;
        var earlier = History(authority)[0];

        // The tab takes the address as the document commits. Its title and the
        // visit change together at the finish, then the record is announced.
        app.Report(engine, new NavigationStarted(page, "https://example.com/article#two", SameDocument: false));
        app.Report(engine, new NavigationCommitted(page, "https://example.com/article#two", SameDocument: false));
        Assert.Equal([typeof(TabsChanged)], Recorded(app).Select(change => change.GetType()));
        app.Report(engine, new NavigationFinished(page, "https://example.com/article#two", "Later title"));
        var changes = Recorded(app);
        Assert.Equal([typeof(TabsChanged), typeof(HistoryChanged), typeof(NavigationRecorded)], changes.Select(change => change.GetType()));
        Assert.Equal(new NavigationRecorded(page, workspace, SpaceId(session["spaces"]![0]!), FirstTab(authority).Id,
            "https://example.com/article#two"), changes[^1]);
        Assert.Equal(("https://example.com/article#two", "Later title"), (FirstTab(authority).Url, FirstTab(authority).Title));
        // A page's title never replaces a name the person gave the tab.
        Assert.Equal("My reading", FirstTab(authority).CustomTitle);
        // A fragment is the same page, so the visit joins its entry.
        Assert.Equal(earlier with { Title = "Later title", LastVisitedAt = History(authority)[0].LastVisitedAt, VisitCount = 5 },
            History(authority)[0]);

        // A second finish of the same document records nothing.
        app.Report(engine, new NavigationFinished(page, "https://example.com/article#two", "Again"));
        Assert.Empty(Recorded(app));

        // A document that commits and never finishes gives the tab its address
        // and records no title or visit.
        var history = History(authority);
        app.Report(engine, new NavigationCommitted(page, "https://example.com/unfinished", SameDocument: false));
        Assert.Equal([typeof(TabsChanged)], Recorded(app).Select(change => change.GetType()));
        Assert.Equal(("https://example.com/unfinished", "Later title"), (FirstTab(authority).Url, FirstTab(authority).Title));
        Assert.Equal(history, History(authority));

        // A blank title is the page saying nothing, not a request to clear.
        Browse(app, engine, page, "https://example.com/untitled", "");
        Assert.Equal(("https://example.com/untitled", "Later title"), (FirstTab(authority).Url, FirstTab(authority).Title));
        Assert.Equal(("https://example.com/untitled", "example.com"), (History(authority)[0].Url, History(authority)[0].Title));
    }

    [Fact]
    public void AQuickWindowOrPeekPageRecordsOnlyAVisit() {
        var session = SavedSession().Document["session"]!;
        var (app, engine, page, workspace) = NavigatingPage(session, transient: true);
        var authority = app.Workspace(workspace);
        using var disposal = app;
        var tab = FirstTab(authority);

        var changes = Browse(app, engine, page, "https://news.example/story", "Story");
        Assert.Equal([typeof(HistoryChanged), typeof(NavigationRecorded)], changes.Select(change => change.GetType()));
        Assert.Null(Assert.IsType<NavigationRecorded>(changes[^1]).TabId);
        Assert.Equal(tab, FirstTab(authority));
        Assert.Equal(("https://news.example/story", "Story", 1), (History(authority)[0].Url, History(authority)[0].Title,
            History(authority)[0].VisitCount));

        // An address history does not keep changes nothing, and is still taken.
        var history = History(authority);
        Assert.Equal([typeof(NavigationRecorded)], Browse(app, engine, page, "crest://extensions", "Extensions")
            .Select(change => change.GetType()));
        Assert.Equal(history, History(authority));
    }

    [Fact]
    public void APageInALockedSpaceRecordsNothing() {
        var session = SavedSession().Document["session"]!;
        var (app, engine, page, workspace) = NavigatingPage(session);
        var authority = app.Workspace(workspace);
        using var disposal = app;
        // The Space asks for authentication from now on, and this process
        // holds no grant for it.
        app.Send(new SetSpaceAccess(workspace, SpaceId(session["spaces"]![0]!), SpaceAccessPolicy.DeviceOwnerAuthentication));
        var before = authority.Current;

        Assert.Empty(Browse(app, engine, page, "https://example.com/secret", "Secret"));
        Assert.Same(before, authority.Current);
    }

    [Fact]
    public void APrivateWorkspaceRecordsIntoItsOwnMemorySession() {
        var session = SavedSession().Document["session"]!.DeepClone().AsObject();
        var (app, engine, page, workspace) = NavigatingPage(session, WorkspaceKind.Private);
        var authority = app.Workspace(workspace);
        using var disposal = app;

        Assert.Contains(Browse(app, engine, page, "https://private.example/", "Private"), change => change is NavigationRecorded);
        Assert.Equal(WorkspaceKind.Private, authority.Kind);
        Assert.Equal("https://private.example/", FirstTab(authority).Url);
        Assert.Equal("https://private.example/", History(authority)[0].Url);
    }
}
