using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A page's live state: what its engine shows reaches readers once per real
/// change and once per drain, a failure stays until the page moves on, and a
/// load the person asks for resolves by the core's address rules.
public sealed class PageLiveStateTests {
    /// The core judges a page's security from the facts its engine reports,
    /// the same way for every engine: plain HTTP is insecure except on this
    /// device's own host, a secure connection is secure until what it carried,
    /// a warning or its certificate says otherwise, and a malicious page
    /// outranks everything.
    [Theory]
    [InlineData("http://example.org/", false, false, false, false, PageMixedContent.None, false, false, "insecure")]
    [InlineData("http://localhost:8080/", false, false, false, false, PageMixedContent.None, false, false, "none")]
    [InlineData("http://app.localhost/", false, false, false, false, PageMixedContent.None, false, false, "none")]
    [InlineData("http://127.0.0.1:5000/", false, false, false, false, PageMixedContent.None, false, false, "none")]
    [InlineData("http://[::1]:5000/", false, false, false, false, PageMixedContent.None, false, false, "none")]
    [InlineData("data:text/html,hi", false, false, false, true, PageMixedContent.None, false, false, "insecure")]
    [InlineData("file:///tmp/page.html", false, false, false, false, PageMixedContent.None, false, false, "none")]
    [InlineData("https://example.org/", true, false, false, false, PageMixedContent.None, false, false, "none")]
    [InlineData("https://example.org/", true, true, false, false, PageMixedContent.None, false, false, "secure")]
    [InlineData("https://example.org/", true, true, false, true, PageMixedContent.None, false, false, "insecure")]
    [InlineData("https://example.org/", true, true, false, true, PageMixedContent.Displayed, false, false, "mixed_content")]
    [InlineData("https://example.org/", true, true, true, false, PageMixedContent.Ran, false, false, "certificate_error")]
    [InlineData("https://example.org/", true, true, false, false, PageMixedContent.None, false, true, "none")]
    [InlineData("https://example.org/", true, true, true, false, PageMixedContent.None, true, false, "dangerous")]
    public void APageSecurityIsJudgedFromWhatItsEngineKnows(string url, bool cryptographic, bool judged, bool certificateError,
        bool warns, PageMixedContent mixed, bool malicious, bool errorPage, string expected) {
        var facts = new PageSecurityFacts(cryptographic, judged, certificateError, warns, mixed, malicious, errorPage);

        Assert.Equal(PageSecurity.Named(expected), PageSecurity.Judging(facts, url));
    }

    /// The address names the document on screen until the next one commits. An
    /// address the person or Crest asks for shows at once, as they spelled it;
    /// where the page heads on its own, where a server sends it, and what an
    /// engine names before it commits never do. A page another one opened for
    /// an address names it until it shows a document.
    [Fact]
    public void AnAddressThePageChoosesShowsOnceItsDocumentDoes() {
        var (app, engine, binding, page, workspace, window, space, _) = LivePage();
        using var disposal = app;
        const string current = "https://current.example/", next = "https://next.example/", other = "https://other.example/",
            blank = "about:blank";
        var secure = new PageSecurityFacts(CryptographicScheme: true, ConnectionJudged: true, CertificateError: false,
            EngineWarns: false, PageMixedContent.None, MaliciousContent: false, ErrorPage: false);
        PageSnapshot Heading(string from, string to) => Showing(from, isLoading: true) with { PendingUrl = to, Security = secure };
        void Report(PageEvent report) => app.Report(engine, report);
        void Begins(string url, string named) {
            Report(new NavigationStarted(page, url, SameDocument: false));
            Report(new PageStateChanged(page, Heading(named, url)));
        }
        void Commits(string url) {
            Report(new NavigationCommitted(page, url, SameDocument: false));
            Report(new PageStateChanged(page, Showing(url) with { Security = secure }));
        }
        void Shows(string? address, bool isSecure = true) {
            var live = app.Pages.Known(page).Live;
            Assert.Equal((address, isSecure), (live.Address, live.Security.IsSecure));
        }
        app.Send(new Navigate(page, current));
        Commits(current);

        // The page heads somewhere itself, and is sent on from there. Its
        // document and what is known of its connection stay, whichever address
        // its engine names meanwhile, until the new document commits.
        Begins(next, named: current);
        Shows(current);
        Report(new PageStateChanged(page, Heading(from: other, to: other)));
        Shows(current);
        Report(new NavigationCommitted(page, current + "moved", SameDocument: true));
        Shows(current + "moved");
        Report(new NavigationCommitted(page, other, SameDocument: false));
        Shows(other);
        Commits(current);

        // An address the person asks for shows at once, without the lock of
        // the document it is about to replace, and stays while its server
        // sends it elsewhere.
        app.Send(new Navigate(page, next));
        Shows(next, isSecure: false);
        Begins(next, named: current);
        Report(new PageStateChanged(page, Heading(from: other, to: other)));
        Shows(next, isSecure: false);

        // The page takes over with a navigation of its own.
        Begins(other, named: current);
        Shows(current);

        // A load that became a download leaves the document, and the page
        // heading there later is the page's own navigation.
        app.Send(new Navigate(page, next));
        Begins(next, named: current);
        Commits(current);
        app.Send(new Navigate(page, next));
        Begins(next, named: current);
        Report(new PageStateChanged(page, Showing(current) with { Security = secure }));
        Begins(next, named: current);
        Shows(current);

        // A page the person chooses to stay on keeps its document, and with it
        // the address and the lock, since the load never begins.
        Commits(current);
        app.Send(new Navigate(page, next));
        var leave = Guid.NewGuid();
        app.Report(engine, new ScriptDialogOpened(leave, page,
            new ScriptDialogQuestion(JavaScriptDialogKind.BeforeUnload, Message: "", DefaultText: "", SourceUrl: current)));
        Shows(next, isSecure: false);
        app.Send(new AnswerScriptDialog(leave, Accepted: false, Text: null));
        Shows(current);

        // A load that ends before it began leaves the page on its document.
        Commits(current);
        app.Send(new Navigate(page, next));
        Report(new PageStateChanged(page, Heading(current, next)));
        Shows(next, isSecure: false);
        Report(new PageStateChanged(page, Heading(current, next) with { IsLoading = false }));
        Shows(current);
        Report(new PageStateChanged(page, Heading(current, next) with { IsLoading = false, Title = "Counts" }));
        Shows(current);
        Assert.Null(app.Pages.Known(page).Live.PendingUrl);
        app.Send(new Navigate(page, next));
        Shows(next, isSecure: false);
        Begins(next, named: current);
        Shows(next, isSecure: false);

        // Going back shows the entry the person goes to once its engine
        // heads there.
        var entries = new[] { new PageHistoryEntry(Guid.NewGuid(), next, "Next"), new PageHistoryEntry(Guid.NewGuid(), current, "Current") };
        Commits(current);
        Report(new PageHistoryReported(page, entries, 1));
        app.Send(new StepHistory(page, -1));
        Assert.Equal(new GoToHistoryEntry(page, entries[0].Id), binding.Commands[^1]);
        Shows(current);
        Begins(next, named: current);
        Shows(next, isSecure: false);

        // Going back again before it gets there goes one entry further, on an
        // engine that shows the entry it left until then.
        entries = [new PageHistoryEntry(Guid.NewGuid(), other, "Other"), .. entries];
        Commits(current);
        Report(new PageHistoryReported(page, entries, 2));
        app.Send(new StepHistory(page, -1));
        Begins(next, named: current);
        app.Send(new StepHistory(page, -1));
        Assert.Equal(new GoToHistoryEntry(page, entries[0].Id), binding.Commands[^1]);
        Commits(other);
        Report(new PageHistoryReported(page, entries, 0));
        Commits(current);

        // A tab the page opens for an address names it while its first load
        // heads there, even when its engine names the empty document first.
        // One opened empty never does, whatever its engine reports first. A
        // move within the empty document shows it.
        foreach (var (opened, reportsEmpty, moves, address) in ((string, bool, bool, string?)[])[
            (next, false, false, next), (next, true, false, next), (next, true, true, blank + "#top"),
            (blank, false, false, null), (blank, true, false, blank)]) {
            app.Report(engine, new PageOffered(Guid.NewGuid(), app.Pages.Known(page).ProfileId, page, WindowId: null, SpaceId: null,
                opened, Foreground: true));
            var opener = page;
            page = Assert.IsType<AdoptOfferedPage>(binding.Commands[^1]).PageId;
            Report(new PageCreated(page));
            if (reportsEmpty) Report(new PageStateChanged(page, Showing(blank)));
            if (moves) Report(new NavigationCommitted(page, blank + "#top", SameDocument: true));
            Report(new NavigationStarted(page, next, SameDocument: false));
            Report(new PageStateChanged(page, PageSnapshot.Blank with { PendingUrl = next, IsLoading = true }));
            Shows(address, isSecure: false);
            page = opener;
        }

        // A Quick Window's page opens a page of its own, which Crest loads in
        // its place: the page still chose it.
        page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, space, null, window, TransientPresentation.QuickWindow));
        app.Report(engine, new PageCreated(page));
        Commits(current);
        app.Report(engine, new PageOffered(Guid.NewGuid(), app.Pages.Known(page).ProfileId, page, WindowId: null, SpaceId: null, other,
            Foreground: true));
        Assert.Equal(new LoadPage(page, other), binding.Commands[^1]);
        Begins(other, named: other);
        Shows(current);
    }

    /// A site typed without a scheme that https can't reach loads over http,
    /// once. An address typed with https://, one Crest holds, and a failure
    /// http can't fix all stay failures.
    [Fact]
    public void OnlyASiteTypedWithoutASchemeFallsBackToHttp() {
        var (app, engine, binding, page, _, window, space, tab) = LivePage();
        app.Send(new ShowTab(window, space, tab));
        var origin = new PaletteOrigin(window, space, tab, page, PaletteSurface.Location);
        PageFailure Unreachable(string url) => new(NavigationError.SecureConnectionFailed, url, ReplacedDocument: true, "net", -113);

        // The palette opens the address with the fallback bound to this page.
        app.Send(new CommitPalettePick(origin, "httpforever.org",
            new PaletteAddressTarget("https://httpforever.org", "http://httpforever.org"), PaletteOpening.Here, Remember: null));
        app.Drain();
        app.Report(engine, new NavigationFailed(page, Unreachable("https://httpforever.org/")));
        Assert.Equal(new LoadPage(page, "http://httpforever.org"), binding.Commands[^1]);
        app.Drain();

        // A held address supplies no fallback, even for schemeless input.
        app.Send(new CommitPalettePick(origin, "example.org",
            new PaletteAddressTarget("https://example.org", null), PaletteOpening.Here, Remember: null));
        var opened = binding.Commands.Count;
        app.Drain();
        app.Report(engine, new NavigationFailed(page, Unreachable("https://example.org/")));
        Assert.Equal(opened, binding.Commands.Count);
        Assert.NotNull(Live(app.Drain()).Failure);

        app.Send(new Navigate(page, "httpforever.com"));
        Assert.Equal(new LoadPage(page, "https://httpforever.com"), binding.Commands[^1]);
        app.Report(engine, new NavigationFailed(page, Unreachable("https://httpforever.com/")));
        Assert.Equal(new LoadPage(page, "http://httpforever.com"), binding.Commands[^1]);
        app.Drain();

        // Each fallback is taken once.
        app.Report(engine, new NavigationFailed(page, Unreachable("https://httpforever.com/")));
        Assert.NotNull(Live(app.Drain()).Failure);

        foreach (var load in new PageIntent[] { new Navigate(page, "https://example.org"), new LoadAddress(page, "https://example.net") }) {
            app.Send(load);
            var loaded = binding.Commands.Count;
            app.Drain();
            app.Report(engine, new NavigationFailed(page, Unreachable(((LoadPage)binding.Commands[^1]).Url)));
            Assert.Equal(loaded, binding.Commands.Count);
            Assert.NotNull(Live(app.Drain()).Failure);
        }

        app.Send(new Navigate(page, "nowhere.example"));
        app.Drain();
        app.Report(engine, new NavigationFailed(page,
            new PageFailure(NavigationError.CannotFindServer, "https://nowhere.example/", ReplacedDocument: true, "net", -105)));
        Assert.Equal(new LoadPage(page, "https://nowhere.example"), binding.Commands[^1]);
    }

    /// A fallback belongs to the load that typed its site: a later load in
    /// the same page, such as the same site typed with https://, or a new
    /// document, ends it, and another page's typed load keeps its own.
    [Fact]
    public void AnHttpFallbackBelongsToItsOwnPagesTypedLoad() {
        var (app, engine, binding, page, workspace, window, space, _) = LivePage();
        PageFailure Unreachable(string url) => new(NavigationError.SecureConnectionFailed, url, ReplacedDocument: true, "net", -113);

        app.Send(new Navigate(page, "example.org"));
        app.Send(new Navigate(page, "https://example.org"));
        var loaded = binding.Commands.Count;
        app.Drain();
        app.Report(engine, new NavigationFailed(page, Unreachable("https://example.org/")));
        Assert.Equal(loaded, binding.Commands.Count);
        Assert.NotNull(Live(app.Drain()).Failure);

        app.Send(new Navigate(page, "example.org"));
        app.Report(engine, new NavigationCommitted(page, "https://example.org/", SameDocument: false));
        loaded = binding.Commands.Count;
        app.Drain();
        app.Report(engine, new NavigationFailed(page, Unreachable("https://example.org/")));
        Assert.Equal(loaded, binding.Commands.Count);
        app.Drain();

        var other = Guid.NewGuid();
        app.Send(new OpenPage(other, workspace, space, null, window));
        app.Report(engine, new PageCreated(other));
        app.Send(new Navigate(page, "example.org"));
        app.Send(new Navigate(other, "example.org"));
        app.Drain();
        app.Report(engine, new NavigationFailed(page, Unreachable("https://example.org/")));
        Assert.Equal(new LoadPage(page, "http://example.org"), binding.Commands[^1]);
        app.Report(engine, new NavigationFailed(other, Unreachable("https://example.org/")));
        Assert.Equal(new LoadPage(other, "http://example.org"), binding.Commands[^1]);
    }

    [Fact]
    public void NavigateLoadsInternalPagesOnlyOnAnEngineThatShowsThemAndNeverInALockedSpace() {
        var session = SavedSession().Document["session"]!;
        var space = SpaceId(session["spaces"]![0]!);
        using var app = new CrestApp();
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium,
            [.. EngineCapability.Required, EngineCapability.InternalPages], IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Open(app, session);
        var authority = app.Workspace(workspace);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, space, null, window));
        app.Report(engine, new PageCreated(page));

        app.Send(new Navigate(page, "chrome://flags"));
        Assert.Equal(new LoadPage(page, "chrome://flags"), binding.Commands[^1]);

        // The Space asks for authentication from now on, and this process
        // holds no grant for it.
        app.Send(new SetSpaceAccess(workspace, space, SpaceAccessPolicy.DeviceOwnerAuthentication));
        Assert.Equal(new SpaceLocked(space), Refusal(app, new Navigate(page, "example.org")));
    }
}
