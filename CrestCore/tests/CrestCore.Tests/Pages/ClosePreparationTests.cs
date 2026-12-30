using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.DownloadFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Closing asks each page it would close whether it may go, one at a time: the
/// first that asks to stay ends it not allowed, a page that goes has nothing to
/// ask, a page that shows another document after agreeing voids the answer, a
/// window asks only the pages that go with it, and quitting with downloads in
/// progress asks the person. Closing tabs asks again instead: it goes once
/// every page it would take agreed as it stands then.
public sealed class ClosePreparationTests {
    #region Fixtures

    /// A window of `platform` over a saved session whose engine asks its pages
    /// before they close, and what the tests do there.
    private sealed class ClosingHost : IDisposable {
        internal CrestApp App { get; }
        internal Engine Engine { get; }
        internal RecordingEngine Binding { get; } = new();
        internal Guid Workspace { get; }
        internal Guid Space { get; }
        internal Guid Window { get; }
        internal IReadOnlyList<Guid> TabIds => [.. App.Workspace(Workspace).Current.KnownSpace(Space).Tabs.Select(tab => tab.Id)];

        /// The pages asked so far, in order.
        internal IReadOnlyList<Guid> Asked => [.. Binding.Commands.OfType<CheckBeforeUnload>().Select(check => check.PageId)];

        internal ClosingHost(DevicePlatform? platform = null) {
            var fixture = SavedSession();
            App = new CrestApp(new AppConfiguration(null, platform ?? DevicePlatform.Windows));
            Engine = App.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), Binding.Run);
            Workspace = TestWorkspaces.Open(App, fixture.Document["session"]!);
            Space = fixture.Space;
            Window = OpenWindow();
        }

        internal Guid OpenWindow(Guid? shown = null) {
            var window = Guid.NewGuid();
            App.Send(new OpenWindow(window, Workspace, Saved: false, null, Space,
                shown is { } tab ? [new ShownTab(Space, tab)] : [], RestoresTabs: true));
            return window;
        }

        internal Guid OpenTab(TabPlacement? placement = null) {
            var tab = Guid.NewGuid();
            App.Send(new OpenTab(Workspace, Window, Space, tab, new TabContent("https://example.test/", null, null),
                placement ?? TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
            return tab;
        }

        internal Guid OpenPage(Guid? tab, Guid? window = null, Guid? peeksFrom = null) {
            var page = tab is { } shown ? HostedPage(App, Workspace, Space, shown, window ?? Window) : Guid.NewGuid();
            if (tab is null)
                App.Send(new OpenPage(page, Workspace, Space, tab, window ?? Window,
                    peeksFrom is null ? null : TransientPresentation.Peek, peeksFrom));
            App.Report(Engine, new PageCreated(page));
            App.Drain();
            return page;
        }

        /// Closes `tabs` together, as the sidebar's selection does.
        internal IReadOnlyList<Change> Close(params Guid[] tabs) =>
            App.Send(new CloseTabs(Workspace, Window, Space, new TabSelection([.. tabs], [], [.. tabs])));

        internal IReadOnlyList<Change> Answer(Guid page, bool leaves) {
            App.Report(Engine, new BeforeUnloadAnswered(page, Proceeds: leaves));
            return App.Drain();
        }

        public void Dispose() => App.Dispose();
    }

    #endregion

    [Fact]
    public void ClosingAsksEachPageInTurnAndTheFirstThatStaysEndsItNotAllowed() {
        var (app, engine, binding, page, workspace, window, space, _) = LivePage();
        using var disposal = app;
        var other = Guid.NewGuid();
        app.Send(new OpenPage(other, workspace, space, null, window));
        app.Report(engine, new PageCreated(other));
        app.Drain();

        var request = Guid.NewGuid();
        Assert.Empty(app.Send(new PrepareToClosePages(request, [page, other])));
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);
        Assert.Equal(new ClosePreparationUnderway(request), Refusal(app, new PrepareToQuit(Guid.NewGuid())));

        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Equal(new CheckBeforeUnload(other), binding.Commands[^1]);
        app.Report(engine, new BeforeUnloadAnswered(other, Proceeds: false));
        Assert.Equal([new CloseReady(request, Allowed: false)], app.Drain());
    }

    [Fact]
    public void APageThatReturnsWhileClosingNeedsItsOwnBeforeUnloadAnswer() {
        var (app, engine, binding, page, workspace, window, space, _) = LivePage();
        using var disposal = app;
        var (opening, last) = (Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenPage(opening, workspace, space, null, window));
        app.Send(new OpenPage(last, workspace, space, null, window));
        app.Report(engine, new PageCreated(last));
        app.Drain();

        var request = Guid.NewGuid();
        app.Send(new PrepareToClosePages(request, [page, opening, last]));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Equal(new CheckBeforeUnload(last), binding.Commands[^1]);
        app.Report(engine, new PageCreated(opening));
        app.Report(engine, new BeforeUnloadAnswered(last, Proceeds: true));
        Assert.Contains(new CloseReady(request, Allowed: false), app.Drain());
    }

    [Fact]
    public void ARendererExitEndsTheQuitWaitingForThatDocument() {
        var (app, engine, _, page, _, window, _, _) = LivePage();
        using var disposal = app;
        app.Send(new PrepareToQuit(window));
        app.Report(engine, new PageCrashed(page, "renderer", 1));
        Assert.Contains(new CloseReady(window, Allowed: false), app.Drain());
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Empty(app.Drain());
    }

    [Fact]
    public void PuttingAwayASharedPageKeepsItUntilTheLastShowingWindowPutsItAway() {
        var fixture = SavedSession();
        var (app, engine, binding, workspace, first) = PageHost(fixture.Document["session"]!, platform: DevicePlatform.Windows);
        using var disposal = app;
        var (second, tab) = (Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenTab(workspace, first, fixture.Space, tab, new TabContent("https://saved.example/", null, null),
            TabPlacement.Saved, AfterTabId: null, Shows: true, TabOpening.Beside));
        app.Send(new OpenWindow(second, workspace, Saved: false, null, fixture.Space, [new ShownTab(fixture.Space, tab)],
            RestoresTabs: true));
        var page = HostedPage(app, workspace, fixture.Space, tab, first);
        app.Report(engine, new PageCreated(page));
        app.Drain();

        Assert.DoesNotContain(new PageRemoved(page), app.Send(new PutAwayTabs(workspace, first, fixture.Space, [tab])));
        Assert.NotNull(app.Pages.Hosted(page));

        Assert.Contains(new PageRemoved(page), app.Send(new PutAwayTabs(workspace, second, fixture.Space, [tab])));
        Assert.Equal(page, Assert.IsType<ClosePage>(binding.Commands[^1]).PageId);
    }

    /// Otherwise the last window stays open and nothing says why.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void AQuestionThatHoldsUpClosingIsReachableFromTheWindowThatHasItsPage(bool movedFromAClosedWindow) {
        var session = TwoSpaceSession();
        var (space, tab, other) = (SpaceId(session["spaces"]![0]!), TabId(session["spaces"]![0]!, 0), SpaceId(session["spaces"]![1]!));
        var (app, engine, _, workspace, source) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        var (window, page, prompt) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenWindow(window, workspace, Saved: false, null, other, [], RestoresTabs: true));
        app.Send(new SetSpaceAccess(workspace, space, SpaceAccessPolicy.DeviceOwnerAuthentication));
        Unlock(app.Send, workspace, space);
        app.Send(new OpenPage(page, workspace, space, tab, movedFromAClosedWindow ? source : window));
        app.Report(engine, new PageCreated(page));
        app.Drain();
        app.Send(new CloseWindow(source));
        if (movedFromAClosedWindow) app.CommitShownPageHandoff(page, source, window);
        app.Send(new LockSpace(space));

        app.Send(new PrepareToQuit(window));
        app.Report(engine, new ScriptDialogOpened(prompt, page, new ScriptDialogQuestion(JavaScriptDialogKind.BeforeUnload, "", "", "")));
        Assert.Contains(new WindowBroughtForward(window), app.Drain());
        Assert.Equal(space, app.Device.OnScreen(window)!.Value.SpaceId);
        Assert.Empty(app.Query(new WindowPromptQueue(window)).Waiting);

        Unlock(app.Send, workspace, space);
        Assert.Equal(prompt, Assert.Single(app.Query(new WindowPromptQueue(window)).Waiting).PromptId);
    }

    [Fact]
    public void CancelingAWindowQuitDoesNotLetAnOldEngineReplyApproveTheNextQuit() {
        var (app, engine, _, page, _, window, _, _) = LivePage();
        using var disposal = app;
        app.Send(new PrepareToQuit(window));
        Assert.Equal([new CloseReady(window, Allowed: false)], app.Send(new CancelQuitPreparation(window)));
        Assert.Equal(new ClosePreparationUnderway(window), Refusal(app, new PrepareToQuit(window)));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Empty(app.Drain());

        app.Send(new PrepareToQuit(window));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Equal([new CloseReady(window, Allowed: true)], app.Drain());
    }

    /// Where questions are answered only through windows, as on Windows,
    /// whether to quit with downloads in progress is the device's question:
    /// a bare answer is refused, and any open window answers it.
    [Fact]
    public void AWindowAnswersWhetherToQuitWithDownloadsWhereOnlyWindowsAnswer() {
        var fixture = SavedSession();
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace, fixture.Space, fixture.Tab, window));
        app.Report(engine, new PageCreated(page));
        app.Report(engine, new EngineDownloadChanged(Transfer(ProfileOf(app, workspace, fixture.Space), page,
            EngineDownloadState.Downloading)));
        app.Drain();

        var request = Guid.NewGuid();
        app.Send(new PrepareToQuit(request));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        var asked = Assert.Single(app.Drain().OfType<QuitWithDownloadsAsked>());

        Assert.Equal(new PromptAnswerNeedsWindow(asked.PromptId),
            Refusal(app, new AnswerQuitWithDownloads(asked.PromptId, Quits: false)));
        var answered = app.Send(new AnswerWindowPrompt(window, new AnswerQuitWithDownloads(asked.PromptId, Quits: false)));
        Assert.Contains(new CloseReady(request, Allowed: false), answered);
    }

    /// Otherwise the question waits unseen behind the window the person closes.
    [Fact]
    public void ClosingAnotherWindowShowsTheQuestionAboutDownloadsWhereOnlyWindowsAnswer() {
        var fixture = SavedSession();
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var (window, page) = (Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        app.Send(new OpenPage(page, workspace, fixture.Space, fixture.Tab, window));
        app.Report(engine, new PageCreated(page));
        app.Report(engine, new EngineDownloadChanged(Transfer(ProfileOf(app, workspace, fixture.Space), page,
            EngineDownloadState.Downloading)));
        app.Drain();

        app.Send(new PrepareToQuit(window));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        var changes = app.Drain();
        var asked = Assert.Single(changes.OfType<QuitWithDownloadsAsked>());
        Assert.Contains(new WindowBroughtForward(window), changes);

        var close = Guid.NewGuid();
        Assert.Equal([new WindowBroughtForward(window), new CloseReady(close, Allowed: false)],
            app.Send(new PrepareToClosePages(close, [page])));

        // The question that waits still decides its own quit.
        Assert.Contains(new CloseReady(window, Allowed: false),
            app.Send(new AnswerWindowPrompt(window, new AnswerQuitWithDownloads(asked.PromptId, Quits: false))));
    }

    /// A quit the person agrees to stops the downloads in progress on their
    /// engine, and goes only once the engine reports them stopped: an engine
    /// handed the quit while a download still runs asks about it on its own.
    [Fact]
    public void QuittingWithDownloadsStopsThemOnTheirEngineBeforeTheQuitGoes() {
        var (app, engine, binding, page, workspace, _, space, _) = LivePage();
        using var disposal = app;
        var profile = ProfileOf(app, workspace, space);
        var running = Transfer(profile, page, EngineDownloadState.Downloading, received: 40);
        app.Report(engine, new EngineDownloadChanged(running));
        app.Drain();

        var request = Guid.NewGuid();
        app.Send(new PrepareToQuit(request));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        var asked = Assert.Single(app.Drain().OfType<QuitWithDownloadsAsked>());

        var answered = app.Send(new AnswerQuitWithDownloads(asked.PromptId, Quits: true));
        Assert.Contains(new PromptSettled(asked.PromptId), answered);
        Assert.DoesNotContain(answered, change => change is CloseReady);
        Assert.Equal(new CancelEngineDownload(profile, running.DownloadId), binding.Commands[^1]);

        app.Report(engine, new EngineDownloadChanged(running with { State = EngineDownloadState.Canceled }));
        Assert.Contains(new CloseReady(request, Allowed: true), app.Drain());
    }

    /// A download the person cancels while asked whether to quit leaves the
    /// question nothing to ask, but the quit still waits for its engine to
    /// report it stopped.
    [Fact]
    public void ADownloadCanceledWhileAskedHoldsTheQuitUntilItsEngineStopsIt() {
        var (app, engine, binding, page, workspace, _, space, _) = LivePage();
        using var disposal = app;
        var profile = ProfileOf(app, workspace, space);
        var running = Transfer(profile, page, EngineDownloadState.Downloading, received: 40);
        app.Report(engine, new EngineDownloadChanged(running));
        app.Drain();

        var request = Guid.NewGuid();
        app.Send(new PrepareToQuit(request));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Single(app.Drain().OfType<QuitWithDownloadsAsked>());

        var canceled = app.Send(new CancelDownload(app.Downloads.Ledger.Items[0].Id, "Canceled."));
        Assert.DoesNotContain(canceled, change => change is CloseReady);
        Assert.Equal(new CancelEngineDownload(profile, running.DownloadId), binding.Commands[^1]);

        app.Report(engine, new EngineDownloadChanged(running with { State = EngineDownloadState.Canceled }));
        Assert.Contains(new CloseReady(request, Allowed: true), app.Drain());
    }

    /// An engine that never reports the downloads a quit stopped holds it
    /// only briefly: the quit goes after the limit without a word from it, as
    /// nothing else would end it.
    [Fact]
    public void AQuitWaitsOnlyBrieflyForEnginesToReportTheDownloadsItStopped() {
        var clock = new TestClock(DateTimeOffset.UtcNow);
        var (app, engine, _, page, workspace, _, space, _) = LivePage(clock);
        using var disposal = app;
        var profile = ProfileOf(app, workspace, space);
        app.Report(engine, new EngineDownloadChanged(Transfer(profile, page, EngineDownloadState.Downloading, received: 40)));
        app.Drain();
        var request = Guid.NewGuid();
        app.Send(new PrepareToQuit(request));
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        var asked = Assert.Single(app.Drain().OfType<QuitWithDownloadsAsked>());
        Assert.DoesNotContain(app.Send(new AnswerQuitWithDownloads(asked.PromptId, Quits: true)), change => change is CloseReady);
        clock.Advance(ClosePreparations.DownloadStopLimit - TimeSpan.FromMilliseconds(1));
        Assert.DoesNotContain(app.Drain(), change => change is CloseReady);
        clock.Advance(TimeSpan.FromMilliseconds(1));
        Assert.Contains(new CloseReady(request, Allowed: true), app.Drain());
    }

    [Fact]
    public void TabCloseAndClearWaitForPermissionAndOfferUndoOnlyAfterClearing() {
        var fixture = SavedSession();
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, fixture.Space, tab, new TabContent("https://example.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        var page = HostedPage(app, workspace, fixture.Space, tab, window);
        app.Report(engine, new PageCreated(page));
        foreach (var url in new[] { "https://example.test/", "https://example.test/next" }) {
            app.Report(engine, new NavigationStarted(page, url, SameDocument: false));
            app.Report(engine, new NavigationCommitted(page, url, SameDocument: false));
            app.Report(engine, new NavigationFinished(page, url, ""));
        }
        app.Report(engine, new PageHistoryReported(page, [
            new PageHistoryEntry(Guid.NewGuid(), "https://example.test/", ""),
            new PageHistoryEntry(Guid.NewGuid(), "https://example.test/next", "")
        ], 1));
        app.Drain();

        app.Send(new CloseTab(workspace, window, fixture.Space, tab));
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: false));
        app.Drain();
        Assert.Contains(app.Workspace(workspace).Current.KnownSpace(fixture.Space).Tabs, item => item.Id == tab);

        var selection = new TabSelection([tab], [], [tab]);
        var context = new CommandContext(window, page, InterfaceLayoutDirection.LeftToRight, SelectionRevision: 7);
        var archive = new ChooseMenuEntry(new SelectionMenuChoice(workspace, fixture.Space, selection, SelectionMenuAction.Archive),
            context);
        Assert.Empty(PlatformActionsIn(app.Send(archive)));
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: false));
        Assert.Empty(PlatformActionsIn(app.Drain()));
        Assert.Contains(app.Workspace(workspace).Current.KnownSpace(fixture.Space).Tabs, item => item.Id == tab);

        var clear = Guid.NewGuid();
        Assert.Empty(PlatformActionsIn(app.Send(new ClearCurrentTabs(workspace, window, fixture.Space, clear))));
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);
        app.Report(engine, new BeforeUnloadAnswered(page, Proceeds: true));
        var cleared = app.Drain();
        Assert.Contains(new OfferClearUndo(fixture.Space, clear, MenuLabel.TabsCleared.Plain(), ArchivedBy: null, KeepsShownTab: false), PlatformActionsIn(cleared));
        Assert.Contains(new PageRemoved(page), cleared);
        Assert.Equal(new ClosePage(page, KeepsState: true), binding.Commands[^1]);
        Assert.DoesNotContain(app.Workspace(workspace).Current.KnownSpace(fixture.Space).Tabs, item => item.Id == tab);

        var engineState = new PageRestoreState("https://example.test/next", [1, 2, 3]);
        app.Report(engine, new PageClosed(page, engineState));
        // The opened.Page.Id tab shows again, so its page opens with it.
        var opened = Assert.Single(app.Send(new RestoreClearedTabs(workspace, window, fixture.Space, clear)).OfType<PageOpened>(),
            opened => opened.Page.TabId == tab);
        Assert.Equal(engineState, Assert.IsType<CreatePage>(binding.Commands[^1]).RestoreState);
        Assert.True(opened.Page.Live.CanGoBack);

        app.Report(engine, new PageCreated(opened.Page.Id));
        app.Drain();
        var delete = new ChooseMenuEntry(new SelectionMenuChoice(workspace, fixture.Space, selection, SelectionMenuAction.Delete),
            context with { PageId = opened.Page.Id });
        Assert.Empty(PlatformActionsIn(app.Send(delete)));
        app.Report(engine, new BeforeUnloadAnswered(opened.Page.Id, Proceeds: true));
        Assert.Contains(new ClearSidebarSelection(fixture.Space, 7), PlatformActionsIn(app.Drain()));
    }

    /// A tab that closes takes its page in every window, so each is asked.
    [Fact]
    public void ClosingATabAsksItsPageInEveryWindow() {
        using var host = new ClosingHost();
        var tab = host.OpenTab();
        var here = host.OpenPage(tab);
        var there = host.OpenPage(tab, host.OpenWindow(tab));

        host.Close(tab);
        host.Answer(here, leaves: true);
        Assert.Equal([here, there], host.Asked);
        Assert.Contains(tab, host.TabIds);
        var closed = host.Answer(there, leaves: true);
        Assert.Equal([here, there], closed.OfType<PageRemoved>().Select(removed => removed.PageId));
        Assert.DoesNotContain(tab, host.TabIds);
    }

    /// Deleting a pinned tab takes the Peek over it, which may hold unsaved
    /// work of its own.
    [Fact]
    public void DeletingAPinnedTabAsksThePeekOverIt() {
        using var host = new ClosingHost();
        var tab = host.OpenTab(TabPlacement.Pinned);
        var page = host.OpenPage(tab);
        var peek = host.OpenPage(tab: null, peeksFrom: page);
        var delete = new DeleteTab(host.Workspace, host.Window, host.Space, tab);

        host.App.Send(delete);
        host.Answer(page, leaves: true);
        Assert.Equal([page, peek], host.Asked);
        host.Answer(peek, leaves: false);
        Assert.Contains(tab, host.TabIds);

        host.App.Send(delete);
        host.Answer(page, leaves: true);
        Assert.Equal([page, peek], host.Answer(peek, leaves: true).OfType<PageRemoved>().Select(removed => removed.PageId));
        Assert.DoesNotContain(tab, host.TabIds);
    }

    /// One page that stays keeps every tab, and asking again starts over.
    [Fact]
    public void OnePageThatStaysKeepsEveryTabUntilAllAgree() {
        using var host = new ClosingHost();
        // The sidebar lists the newest tab first.
        var (second, first) = (host.OpenTab(), host.OpenTab());
        var (firstPage, secondPage) = (host.OpenPage(first), host.OpenPage(second));

        host.Close(first, second);
        host.Answer(firstPage, leaves: true);
        Assert.Empty(host.Answer(secondPage, leaves: false));
        Assert.Superset(new HashSet<Guid> { first, second }, host.TabIds.ToHashSet());

        host.Close(first, second);
        host.Answer(firstPage, leaves: true);
        host.Answer(secondPage, leaves: true);
        Assert.Equal([firstPage, secondPage, firstPage, secondPage], host.Asked);
        Assert.Empty(host.TabIds.Intersect([first, second]));
    }

    /// A page that opens, or shows another document, while the others answer
    /// is asked before any of them goes.
    [Fact]
    public void PagesThatChangeWhileOthersAnswerAreAskedAgain() {
        using var host = new ClosingHost();
        var (first, second) = (host.OpenTab(), host.OpenTab());
        var firstPage = host.OpenPage(first);

        host.Close(first, second);
        var opened = host.OpenPage(second);
        host.Answer(firstPage, leaves: true);
        Assert.Equal([firstPage, opened], host.Asked);
        host.App.Report(host.Engine, new NavigationStarted(firstPage, "https://example.test/next", SameDocument: false));
        host.App.Report(host.Engine, new NavigationCommitted(firstPage, "https://example.test/next", SameDocument: false));
        host.Answer(opened, leaves: true);
        Assert.Equal([firstPage, opened, firstPage], host.Asked);
        Assert.Contains(first, host.TabIds);
        host.Answer(firstPage, leaves: true);
        Assert.Empty(host.TabIds.Intersect([first, second]));
    }

    /// While a page asks about one close, another says nothing and leaves the
    /// question alone, but a tab with no page to ask still closes.
    [Fact]
    public void AnotherCloseWhileAPageAsksIsQuietAndLeavesTheQuestionAlone() {
        using var host = new ClosingHost();
        var (asking, other, unloaded) = (host.OpenTab(), host.OpenTab(), host.OpenTab());
        var (askingPage, _) = (host.OpenPage(asking), host.OpenPage(other));
        host.Close(asking);

        Assert.Empty(host.Close(other));
        Assert.Empty(host.Close(asking));
        host.Close(unloaded);
        Assert.Equal([askingPage], host.Asked);
        Assert.DoesNotContain(unloaded, host.TabIds);

        host.Answer(askingPage, leaves: true);
        Assert.DoesNotContain(asking, host.TabIds);
        Assert.Contains(other, host.TabIds);
    }

    /// The recent tabs a window holds learn whether the highlighted tab
    /// closed: not when its page stays, another close asks, or the window left
    /// the Space they are held for before the page answered.
    [Fact]
    public void ClosingARecentTabAnswersWhetherItClosed() {
        using var host = new ClosingHost(DevicePlatform.Desktop);
        var (first, second) = (host.OpenTab(), host.OpenTab());
        var (firstPage, secondPage) = (host.OpenPage(first), host.OpenPage(second));
        CloseRecentTab Closing(Guid tab, Guid? held = null) =>
            new(Guid.NewGuid(), host.Window, held ?? host.Space, host.Space, tab, IsLastHeld: false);
        static bool Closed(IReadOnlyList<Change> changes) => Assert.Single(changes.OfType<CloseReady>()).Allowed;

        Assert.False(Closed(host.App.Send(Closing(second, held: Guid.NewGuid()))));
        Assert.Empty(host.App.Send(Closing(second)));
        Assert.False(Closed(host.App.Send(Closing(first))));
        Assert.False(Closed(host.Answer(secondPage, leaves: false)));
        Assert.Contains(second, host.TabIds);

        host.App.Send(Closing(second));
        Assert.True(Closed(host.Answer(secondPage, leaves: true)));
        Assert.DoesNotContain(second, host.TabIds);

        host.App.Send(Closing(first));
        var elsewhere = Guid.NewGuid();
        host.App.Send(new CreateSpace(host.Workspace, host.Window, elsewhere));
        host.App.Send(new ShowSpace(host.Window, elsewhere));
        Assert.False(Closed(host.Answer(firstPage, leaves: true)));
        Assert.Contains(first, host.TabIds);
    }

    /// A clear keeps the tab it was asked to keep, whatever the window shows
    /// once its pages have answered, and a tab that went keeps nothing rather
    /// than clearing the rest.
    [Fact]
    public void AClearKeepsTheTabItNamesAndRefusesOneThatWent() {
        using var host = new ClosingHost();
        var (other, kept) = (host.OpenTab(), host.OpenTab());
        var page = host.OpenPage(other);
        ClearCurrentTabs Clear() => new(host.Workspace, host.Window, host.Space, Guid.NewGuid(), kept);

        host.App.Send(Clear());
        host.App.Send(new ShowTab(host.Window, host.Space, other));
        host.Answer(page, leaves: true);
        Assert.Contains(kept, host.TabIds);
        Assert.DoesNotContain(other, host.TabIds);

        var last = host.OpenTab();
        host.Close(kept);
        Assert.Equal(new UnknownTab(kept), Refusal(host.App, Clear()));
        Assert.Contains(last, host.TabIds);
    }

    /// An operation no open window asked for goes on once its pages agree,
    /// and a window that shows the tabs hears what follows.
    [Fact]
    public void ACloseNoWindowAskedForGoesOnOnceItsPagesAgree() {
        using var host = new ClosingHost();
        var tab = host.OpenTab();
        var page = host.OpenPage(tab);
        var clear = Guid.NewGuid();

        host.App.Send(new ClearCurrentTabs(host.Workspace, Guid.NewGuid(), host.Space, clear));
        var cleared = host.Answer(page, leaves: true);
        Assert.Equal(new PlatformActionRequested(host.Window, new OfferClearUndo(host.Space, clear, MenuLabel.TabsCleared.Plain(), ArchivedBy: null, KeepsShownTab: false)),
            Assert.Single(cleared.OfType<PlatformActionRequested>()));
        Assert.DoesNotContain(tab, host.TabIds);
    }

    [Fact]
    public void UnloadingTheShownTabHoldsItsCardUntilReselected() {
        var fixture = SavedSession();
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, fixture.Space, tab, new TabContent("https://example.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        var page = HostedPage(app, workspace, fixture.Space, tab, window);
        app.Report(engine, new PageCreated(page));
        app.Drain();

        var context = new CommandContext(window, page, InterfaceLayoutDirection.LeftToRight);
        var unloaded = app.Send(new ChooseMenuEntry(new TabMenuChoice(workspace, fixture.Space, tab, TabMenuAction.Unload), context));
        Assert.Contains(new PageRemoved(page), unloaded);
        var held = Assert.Single(unloaded.OfType<WindowChanged>()).Window.Cards.Single(cards => cards.SpaceId == fixture.Space);
        Assert.Equal([tab], held.TabIds);
        Assert.Equal([tab], held.HeldUnloadedTabIds);

        var selected = Assert.Single(app.Send(new ShowTab(window, fixture.Space, tab)).OfType<WindowChanged>());
        Assert.Empty(selected.Window.Cards.Single(cards => cards.SpaceId == fixture.Space).HeldUnloadedTabIds);
    }

    [Fact]
    public void ClosingAWindowAsksOnlyThePagesThatGoWithIt() {
        var session = TwoSpaceSession();
        var (app, engine, binding, workspace, window) = PageHost(session);
        using var disposal = app;
        var (space, lent) = (session["spaces"]![0]!, session["spaces"]![1]!);
        Guid Live(Guid owner, Guid spaceId, Guid? tabId, Guid host) {
            var page = Guid.NewGuid();
            app.Send(new OpenPage(page, owner, spaceId, tabId, host));
            app.Report(engine, new PageCreated(page));
            return page;
        }
        Live(workspace, SpaceId(space), TabId(space, 0), window);
        // A torn-off tab's window borrows its Space, and the private window
        // keeps a workspace of its own.
        var borrowed = TestWorkspaces.Borrow(app, workspace, lent);
        var borrowedWindow = Guid.NewGuid();
        app.Send(new OpenWindow(borrowedWindow, borrowed, Saved: false, null, null, [], RestoresTabs: true));
        var borrowedPage = Live(borrowed, SpaceId(lent), null, borrowedWindow);
        var privateWorkspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, Seed: null)));
        var privateWindow = Guid.NewGuid();
        app.Send(new OpenWindow(privateWindow, privateWorkspace, Saved: false, null, null, [], RestoresTabs: true));
        var privatePage = Live(privateWorkspace, app.Workspace(privateWorkspace).Current.Spaces.Single().Id, null, privateWindow);
        app.Drain();

        // The borrowed window's page goes with it, so it is asked.
        var torn = Guid.NewGuid();
        Assert.Empty(app.Send(new PrepareToCloseWindows(torn, [borrowedWindow])));
        Assert.Equal(new CheckBeforeUnload(borrowedPage), binding.Commands[^1]);

        // The workspace's other windows keep an ordinary window's pages, so it
        // asks none and is ready at once, even while another close waits.
        int asked = binding.Commands.Count;
        var ordinary = Guid.NewGuid();
        Assert.Equal([new CloseReady(ordinary, Allowed: true)], app.Send(new PrepareToCloseWindows(ordinary, [window])));
        Assert.Equal(asked, binding.Commands.Count);
        app.Report(engine, new BeforeUnloadAnswered(borrowedPage, Proceeds: true));
        Assert.Equal([new CloseReady(torn, Allowed: true)], app.Drain());

        // The private window's pages go with it, as does every other page of
        // its workspace, whichever window hosts it, and one may keep it open.
        var privateQuick = Live(privateWorkspace, app.Workspace(privateWorkspace).Current.Spaces.Single().Id, null, window);
        app.Drain();
        var closingPrivate = Guid.NewGuid();
        app.Send(new PrepareToCloseWindows(closingPrivate, [privateWindow]));
        Assert.Equal(new CheckBeforeUnload(privatePage), binding.Commands[^1]);
        app.Report(engine, new BeforeUnloadAnswered(privatePage, Proceeds: true));
        Assert.Equal(new CheckBeforeUnload(privateQuick), binding.Commands[^1]);
        app.Report(engine, new BeforeUnloadAnswered(privateQuick, Proceeds: false));
        Assert.Equal([new CloseReady(closingPrivate, Allowed: false)], app.Drain());
    }
}
