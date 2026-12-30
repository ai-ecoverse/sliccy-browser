using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.PaletteFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Pages an engine opens by itself, links it asks the core about, and links it
/// stages for a Peek's first load: the core decides where an offered page
/// goes and refuses what a Space may not take, answers what a link does by
/// the link rules, and routes a staged link only to a page of its source's
/// engine and profile.
public sealed class OfferedPageTests {
    [Theory]
    [InlineData("top", null, true)]
    [InlineData("bottom", null, false)]
    [InlineData("afterCurrent", null, false)]
    [InlineData("bottom", "afterCurrent", false)]
    [InlineData("afterCurrent", "top", false)]
    public void TabsAPageOpensFollowTheLinkPositionOrElseTheNewTabPositionAndKeepTheirOpener(string newTabs, string? links,
        bool foreground) {
        var (space, profile, otherSpace) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var (head, sourceTab, tail) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var session = SessionOf(
            SpaceOf(space, profile, "Work", tabs: [TabOf(head), TabOf(sourceTab), TabOf(tail)]),
            SpaceOf(otherSpace, Guid.NewGuid(), "Personal"));
        var (app, engine, binding, workspace, window) = PageHost(session, engineKind: EngineKind.Chromium);
        using var disposal = app;
        app.Send(new SetAppPreferences(workspace, AppPreferences.Default with {
            NewTabPosition = NewTabPosition.Named(newTabs)!,
            LinkTabPosition = NewTabPosition.Named(links)
        }));
        app.Send(new ShowTab(window, space, sourceTab));
        var source = HostedPage(app, workspace, space, sourceTab, window);
        app.Report(engine, new PageCreated(source));
        app.Drain();
        var otherTabs = CurrentTabs(app, workspace, otherSpace);

        var offer = Guid.NewGuid();
        app.Report(engine, new PageOffered(offer, profile, source, window, SpaceId: null,
            "https://link.example/", foreground, PlacesAsNewTab: true));
        var adopted = Assert.Single(app.Drain().OfType<OfferedPageAdopted>());
        Assert.Equal((window, space), (adopted.WindowId, adopted.SpaceId));
        Assert.Equal(new AdoptOfferedPage(adopted.PageId, offer, profile, IsPrivate: false, window), binding.Commands[^1]);
        Assert.Equal(sourceTab, app.Pages.Hosted(adopted.PageId)?.OpenerTabId);
        Assert.Equal(foreground ? adopted.TabId : sourceTab, app.Device.Snapshot(workspace, window)?.Tab(space));
        Assert.Equal(space, app.Device.Snapshot(workspace, window)?.ShownSpaceId);
        Guid[] expected = new Dictionary<string, Guid[]> {
            ["top"] = [adopted.TabId, head, sourceTab, tail],
            ["bottom"] = [head, sourceTab, tail, adopted.TabId],
            ["afterCurrent"] = [head, sourceTab, adopted.TabId, tail]
        }[links ?? newTabs];
        Assert.Equal(expected, CurrentTabs(app, workspace, space).Select(tab => tab.Id));
        Assert.Equal(otherTabs, CurrentTabs(app, workspace, otherSpace));

        // A tab the page opens by itself goes there too, in the order they
        // opened while links open after the current tab.
        app.Report(engine, new PageOffered(Guid.NewGuid(), profile, source, window, SpaceId: null,
            "https://page-offer.example/", Foreground: false));
        var pageOffer = Assert.Single(app.Drain().OfType<OfferedPageAdopted>());
        expected = new Dictionary<string, Guid[]> {
            ["top"] = [pageOffer.TabId, .. expected],
            ["bottom"] = [.. expected, pageOffer.TabId],
            ["afterCurrent"] = [head, sourceTab, adopted.TabId, pageOffer.TabId, tail]
        }[links ?? newTabs];
        Assert.Equal(expected, CurrentTabs(app, workspace, space).Select(tab => tab.Id));
    }

    /// A link picked from a page's own menu goes where links open, whether or
    /// not the person chose a place for them, also when its engine names no
    /// page for it. A page opens a picked link once: a tab offered later for
    /// the same address with no page named, as an extension's is, goes beside
    /// the tab the window shows.
    [Theory]
    [InlineData("top", null, new[] { 3, 2, 1, 0, 4 })]
    [InlineData("bottom", null, new[] { 0, 4, 1, 2, 3 })]
    [InlineData("top", "bottom", new[] { 0, 4, 1, 2, 3 })]
    [InlineData("top", "afterCurrent", new[] { 0, 1, 2, 3, 4 })]
    [InlineData("afterCurrent", null, new[] { 0, 1, 2, 3, 4 })]
    public void LinksPickedFromAPageMenuGoWhereLinksOpen(string newTabs, string? links, int[] expected) {
        var (space, profile, sourceTab, tail) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var (app, engine, _, workspace, window) = PageHost(
            SessionOf(SpaceOf(space, profile, "Work", tabs: [TabOf(sourceTab), TabOf(tail)])));
        using var disposal = app;
        app.Send(new SetAppPreferences(workspace, AppPreferences.Default with {
            NewTabPosition = NewTabPosition.Named(newTabs)!,
            LinkTabPosition = NewTabPosition.Named(links)
        }));
        app.Send(new ShowTab(window, space, sourceTab));
        var source = HostedPage(app, workspace, space, sourceTab, window);
        app.Report(engine, new PageCreated(source));
        app.Drain();
        Guid Offered(string url, bool namesSource = true) {
            app.Report(engine, new PageOffered(Guid.NewGuid(), profile, namesSource ? source : null, window, SpaceId: null, url,
                Foreground: false));
            return Assert.Single(app.Drain().OfType<OfferedPageAdopted>()).TabId;
        }
        // An engine may name no page for a link picked from its menu.
        Guid Picked(int link) {
            app.Send(new PickMenuLink(source, $"https://menu.example/{link}"));
            return Offered($"https://menu.example/{link}", namesSource: link != 2);
        }

        List<Guid> tabs = [sourceTab, Picked(1), Picked(2), Picked(3), tail];
        Assert.Equal(expected.Select(index => tabs[index]), CurrentTabs(app, workspace, space).Select(tab => tab.Id));

        var unnamed = Offered("https://menu.example/3", namesSource: false);
        var row = CurrentTabs(app, workspace, space).Select(tab => tab.Id).ToList();
        Assert.Equal(unnamed, row[row.IndexOf(sourceTab) + 1]);
    }

    /// A pinned tab a group shares keeps one page, which the Space its window
    /// shows uses: what the page opens goes to that Space while it shows the
    /// page, and to the page's own Space once the window shows another.
    [Fact]
    public void ASharedPinsPageOpensTabsAndQuickWindowsInTheSpaceShowingIt() {
        var (work, client, personal, profile, pin) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var session = SessionOf(
            SpaceOf(work, profile, "Work", tabs: [TabOf(pin, placement: "pinned")]),
            Joined(SpaceOf(client, Guid.NewGuid(), "Client"), work, profile, at: 100),
            SpaceOf(personal, Guid.NewGuid(), "Personal"));
        var (app, engine, binding, workspace, window) = PageHost(session);
        using var disposal = app;
        app.Send(new ShowTab(window, work, pin));
        var source = HostedPage(app, workspace, work, pin, window);
        app.Report(engine, new PageCreated(source));
        app.Send(new ShowSpace(window, client));
        app.Send(new ShowTab(window, client, pin));
        app.Drain();

        var tabOffer = Guid.NewGuid();
        app.Report(engine, new PageOffered(tabOffer, profile, source, WindowId: null, SpaceId: null,
            "https://tab.example/", Foreground: false));
        var tab = Assert.Single(app.Drain().OfType<OfferedPageAdopted>());
        Assert.Equal((window, client), (tab.WindowId, tab.SpaceId));
        Assert.Contains(CurrentTabs(app, workspace, client), item => item.Id == tab.TabId);
        Assert.DoesNotContain(CurrentTabs(app, workspace, work), item => item.Id == tab.TabId);

        app.Report(engine, new PageOffered(Guid.NewGuid(), profile, source, WindowId: null, SpaceId: work,
            "https://popup.example/", Foreground: true));
        var popup = Assert.Single(app.Drain().OfType<OfferedWindowAdopted>());
        Assert.Equal((window, client, source), (popup.WindowId, popup.SpaceId, popup.SourcePageId));

        app.Send(new ShowSpace(window, personal));
        app.Report(engine, new PageOffered(Guid.NewGuid(), profile, source, WindowId: null, SpaceId: null,
            "https://background.example/", Foreground: false));
        var background = Assert.Single(app.Drain().OfType<OfferedPageAdopted>());
        Assert.Equal((window, work), (background.WindowId, background.SpaceId));
    }

    [Fact]
    public void RestoringAnUnloadedTabLoadsItsAddressAndLeavesAnAdoptedPagesNavigationAlone() {
        var session = SavedSession().Document["session"]!;
        var spaceState = session["spaces"]![0]!;
        var space = SpaceId(spaceState);
        var (app, engine, binding, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        var (_, source) = LiveTab(app, engine, workspace, window, space);
        var offerId = Guid.NewGuid();
        app.Report(engine, new PageOffered(offerId, ProfileId(spaceState), source, window, SpaceId: null,
            AddressResolution.AboutBlank, Foreground: true));
        var adopted = Assert.Single(app.Drain().OfType<OfferedPageAdopted>());
        app.Report(engine, new PageCreated(adopted.PageId));
        var before = binding.Commands.Count;

        app.Send(new RestoreTabPage(Guid.NewGuid(), workspace, space, adopted.TabId, window));
        Assert.Equal(before, binding.Commands.Count);

        const string address = "https://restored.example/";
        var (tab, page) = (Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenTab(workspace, window, space, tab, new TabContent(address, View: null, Title: null),
            TabPlacement.Current, AfterTabId: null, Shows: false, TabOpening.Beside));
        app.Send(new RestoreTabPage(page, workspace, space, tab, window));

        Assert.Equal(page, Assert.IsType<CreatePage>(binding.Commands[^2]).PageId);
        Assert.Equal(new LoadPage(page, address), binding.Commands[^1]);
    }

    [Fact]
    public void RestoringASharedPinLoadsItsAddressInTheViewingSpace() {
        const string address = "https://shared-pin.example/";
        var (work, client, profile, pin) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var session = SessionOf(
            SpaceOf(work, profile, "Work", tabs: [TabOf(pin, url: address, placement: "pinned")]),
            Joined(SpaceOf(client, Guid.NewGuid(), "Client"), work, profile, at: 100));
        var (app, _, binding, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        app.Send(new ShowSpace(window, client));
        // The Space the window started in had opened the pin's page.
        app.Send(new ReleasePage(Assert.Single(app.Pages.All, page => page.TabId == pin).Id, KeepsState: false));
        app.Send(new ShowTab(window, client, pin));

        var page = Assert.Single(app.Pages.All, page => page.TabId == pin);
        Assert.Equal(client, page.SpaceId);
        Assert.Equal(new LoadPage(page.Id, address), binding.Commands[^1]);
    }

    [Theory]
    [InlineData("desktop")]
    [InlineData("windows")]
    public void AnOfferedExternalApplicationTargetIsDiscardedWithoutOpeningATab(string platform) {
        var session = SavedSession().Document["session"]!;
        var spaceState = session["spaces"]![0]!;
        var space = SpaceId(spaceState);
        var (app, engine, binding, workspace, window) = PageHost(session, platform: DevicePlatform.Named(platform),
            engineKind: EngineKind.Chromium);
        using var disposal = app;
        var (tab, source) = LiveTab(app, engine, workspace, window, space);
        var tabs = CurrentTabs(app, workspace, space).Select(held => held.Id).ToArray();
        var offer = Guid.NewGuid();

        app.Report(engine, new PageOffered(offer, ProfileId(spaceState), source, WindowId: null,
            SpaceId: null, "mailto:person@example.com?subject=Example", Foreground: true));

        Assert.Empty(app.Drain().OfType<OfferedPageAdopted>());
        Assert.Equal(new RejectOfferedPage(offer), binding.Commands[^1]);
        Assert.Equal(tabs, CurrentTabs(app, workspace, space).Select(held => held.Id));
        Assert.Contains(tab, tabs);
    }

    /// A reloaded interface sees who still has to present each popup.
    [Fact]
    public void WindowsPopupHandoffSurvivesReloadAndReleasesPagesWhenTheirOwnerGoes() {
        var session = SavedSession().Document["session"]!;
        var spaceState = session["spaces"]![0]!;
        var space = SpaceId(spaceState);
        var (app, engine, _, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        var (tab, source) = LiveTab(app, engine, workspace, window, space);
        OfferedWindowAdopted OfferPopup() {
            app.Report(engine, new PageOffered(Guid.NewGuid(), ProfileId(spaceState), source, WindowId: null,
                SpaceId: space, "https://popup.example/", Foreground: true));
            var adoption = Assert.Single(app.Drain().OfType<OfferedWindowAdopted>());
            app.Report(engine, new PageCreated(adoption.PageId));
            return adoption;
        }
        var pending = OfferPopup();
        var opened = OfferPopup();
        var frame = Guid.NewGuid();
        app.Send(new AssignOfferedWindow(opened.PageId, frame));
        app.Send(new CompleteOfferedWindow(opened.PageId, frame));
        var assigned = opened with { ShellWindowId = frame };
        var notices = app.Query(new CatchUp()).Changes.OfType<OfferedWindowAdopted>().ToArray();
        Assert.Equal(2, notices.Length);
        Assert.Contains(pending, notices);
        Assert.Contains(assigned, notices);

        var changes = app.Send(new CloseTab(workspace, window, space, tab));
        Assert.Contains(new PageRemoved(pending.PageId), changes);
        Assert.Equal(assigned, Assert.Single(app.Query(new CatchUp()).Changes.OfType<OfferedWindowAdopted>()));

        app.Report(engine, new PageClosed(assigned.PageId, RestoreState: null));
        Assert.Contains(new PageRemoved(assigned.PageId), app.Drain());
        Assert.Empty(app.Query(new CatchUp()).Changes.OfType<OfferedWindowAdopted>());
    }

    [Fact]
    public void SweepingTheLastPopupOnAnEngineUpdatesItsOfferInTheSameTurn() {
        var session = SavedSession().Document["session"]!;
        var (app, _, _, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        var other = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium,
            [.. EngineCapability.Required, EngineCapability.Inspector], IsDefault: false), _ => { });
        var spaceState = session["spaces"]![0]!;
        var space = SpaceId(spaceState);
        var origin = new SiteOrigin("https", "source.example", 443);
        app.Send(new ChooseSiteEngine(space, origin, EngineKind.Chromium));
        var (sourceTab, source) = LiveTab(app, other, workspace, window, space);
        app.Report(other, new PageOffered(Guid.NewGuid(), ProfileId(spaceState), source, WindowId: null,
            SpaceId: space, "https://popup.example/", Foreground: true));
        var popup = Assert.Single(app.Drain().OfType<OfferedWindowAdopted>());
        Assert.Contains(EngineCapability.Inspector, app.PublishedEngines.Offered);

        var changes = app.Send(new CloseTab(workspace, window, space, sourceTab));
        Assert.Contains(new PageRemoved(popup.PageId), changes);
        Assert.DoesNotContain(EngineCapability.Inspector, Assert.Single(changes.OfType<EnginesChanged>()).Roster.Offered);
        Assert.DoesNotContain(EngineCapability.Inspector,
            Assert.Single(app.Query(new CatchUp()).Changes.OfType<EnginesChanged>()).Roster.Offered);
    }

    [Fact]
    public void OnlyTheClaimingFrameCompletesAnOfferedWindowAndIncompleteClaimsExpire() {
        var clock = new TestClock(DateTimeOffset.UtcNow);
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows), clock, new TestIds());
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.Required, IsDefault: true), _ => { });
        var session = SavedSession().Document["session"]!;
        var workspace = TestWorkspaces.Open(app, session);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var spaceState = session["spaces"]![0]!;
        var space = SpaceId(spaceState);
        var (_, source) = LiveTab(app, engine, workspace, window, space);
        app.Report(engine, new PageOffered(Guid.NewGuid(), ProfileId(spaceState), source, WindowId: null,
            SpaceId: space, "https://popup.example/", Foreground: true));
        var popup = Assert.Single(app.Drain().OfType<OfferedWindowAdopted>());
        var frame = Guid.NewGuid();
        var otherFrame = Guid.NewGuid();
        app.Send(new AssignOfferedWindow(popup.PageId, frame));
        app.Send(new AssignOfferedWindow(popup.PageId, otherFrame));
        app.Send(new CompleteOfferedWindow(popup.PageId, otherFrame));
        Assert.Equal(frame, Assert.Single(app.Query(new CatchUp()).Changes.OfType<OfferedWindowAdopted>()).ShellWindowId);

        clock.Now += TimeSpan.FromMinutes(1);
        var changes = app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        Assert.Contains(new PageRemoved(popup.PageId), changes);
        Assert.NotNull(app.Pages.Hosted(source));
    }

    [Fact]
    public void APersonsQuickWindowOwnsItsPageAcrossReloadAndNativeClose() {
        var session = SavedSession().Document["session"]!;
        var (app, engine, binding, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        var frame = Guid.NewGuid();
        var space = SpaceId(session["spaces"]![0]!);
        var open = new OpenQuickWindowPage(frame, workspace, space, window);
        app.Send(open);
        app.Send(open);
        Assert.Equal(frame, Assert.Single(binding.Commands.OfType<CreatePage>()).WindowId);
        app.Report(engine, new PageCreated(frame));
        app.Drain();
        app.Report(engine, new PageCreationFailed(frame));
        Assert.Empty(app.Drain());
        app.Send(new ReleaseQuickWindowPage(frame, Guid.NewGuid()));
        Assert.NotNull(app.Pages.Hosted(frame));
        app.Report(engine, new PageClosed(frame, RestoreState: null));
        Assert.Contains(new PageRemoved(frame), app.Drain());
        Assert.Null(app.Pages.Hosted(frame));
    }

    [Fact]
    public void AStandaloneQuickWindowDoesNotNeedAnOpenBrowserWindow() {
        var session = SavedSession().Document["session"]!;
        var (app, engine, binding, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        app.Send(new CloseWindow(window));
        var frame = Guid.NewGuid();
        var space = Assert.IsType<Guid>(app.Query(new StandaloneQuickWindowSpace()).SpaceId);

        var opened = app.Send(new OpenQuickWindowPage(frame, workspace, space, WindowId: null));

        Assert.Equal(frame, Assert.Single(opened.OfType<PageOpened>()).Page.WindowId);
        Assert.Equal(frame, Assert.Single(binding.Commands.OfType<CreatePage>()).WindowId);
        Assert.True(app.Query(new WindowToReopen([frame])).OpensWindow);

        app.Report(engine, new PageCreated(frame));
        const string address = "https://standalone.example/";
        var origin = new PaletteOrigin(frame, space, TabId: null, PageId: frame, PaletteSurface.Detached);
        var rows = Ranked(app.Query(Matching(origin, address)));
        var move = Assert.Single(rows.Select(row => row.Primary.Move).OfType<PaletteNativeOpenMove>(),
            move => move.Address == address);
        Assert.Equal(origin, move.Origin);
        var otherFrame = origin with { WindowId = Guid.NewGuid() };
        Assert.IsType<WindowNotOpen>(Assert.Throws<Rejected>(() =>
            app.Query(Matching(otherFrame, address))).Rejection);

        app.Send(new ReleaseQuickWindowPage(frame, frame));
        Assert.Equal(new ClosePage(frame, KeepsState: false), binding.Commands[^1]);
    }

    [Fact]
    public void ARefusedQuickWindowArchiveKeepsThePageForAnotherClose() {
        var session = GuardedSession(withOpenSecondSpace: true);
        var guarded = Identity(session);
        var (app, engine, binding, workspace, window) = PageHost(session, platform: DevicePlatform.Windows);
        using var disposal = app;
        Unlock(app.Send, workspace, guarded.Space);
        var frame = Guid.NewGuid();
        app.Send(new OpenQuickWindowPage(frame, workspace, guarded.Space, window));
        app.Report(engine, new PageCreated(frame));
        app.Send(new Navigate(frame, "https://saved.example/"));
        app.Send(new LockSpace(guarded.Space));

        var close = new ReleaseQuickWindowPage(frame, frame, Archives: true);
        Assert.Equal(new SpaceLocked(guarded.Space), Refusal(app, close));
        Assert.NotNull(app.Pages.Hosted(frame));
        Assert.DoesNotContain(binding.Commands, command => command is ClosePage { PageId: var id } && id == frame);

        Unlock(app.Send, workspace, guarded.Space);
        Assert.Contains(new PageRemoved(frame), app.Send(close));
        Assert.Equal(new ClosePage(frame, KeepsState: false), binding.Commands[^1]);
    }

    [Fact]
    public void NoSpaceTakesAnOfferedPageItMayNotHost() {
        var session = GuardedSession(withOpenSecondSpace: true);
        var locked = Identity(session);
        var open = session["spaces"]![1]!;
        var (app, engine, binding, workspace, window) = PageHost(session);
        using var disposal = app;
        int tabs = app.Workspace(workspace).Current.Spaces.Sum(space => space.Tabs.Count);
        void Refused(PageOffered offer) {
            app.Report(engine, offer);
            Assert.Equal(new RejectOfferedPage(offer.OfferId), binding.Commands[^1]);
            Assert.Empty(app.Drain().OfType<OfferedPageAdopted>());
            Assert.Equal(tabs, app.Workspace(workspace).Current.Spaces.Sum(space => space.Tabs.Count));
        }

        // A locked Space, one of another profile, and a window that is not
        // open or not named take nothing.
        Refused(new PageOffered(Guid.NewGuid(), locked.Profile, null, window, locked.Space, "https://locked.example/", true));
        Refused(new PageOffered(Guid.NewGuid(), ProfileId(open), null, window, locked.Space, "https://other.example/", true));
        Refused(new PageOffered(Guid.NewGuid(), ProfileId(open), null, Guid.NewGuid(), SpaceId(open), "https://closed.example/", true));
        Refused(new PageOffered(Guid.NewGuid(), ProfileId(open), null, WindowId: null, SpaceId(open), "https://nowhere.example/", true));

        // Unlocked, the Space takes it.
        Unlock(app.Send, workspace, locked.Space);
        app.Report(engine, new PageOffered(Guid.NewGuid(), locked.Profile, null, window, locked.Space, "https://unlocked.example/", true));
        Assert.Single(app.Drain().OfType<OfferedPageAdopted>());
        tabs++;

        // A Space being deleted takes nothing.
        app.Send(new BeginDeletingSpace(workspace, window, SpaceId(open), Guid.NewGuid()));
        app.Drain();
        Refused(new PageOffered(Guid.NewGuid(), ProfileId(open), null, window, SpaceId(open), "https://deleting.example/", true));
    }

    [Fact]
    public void AStagedLinkLoadsOnlyInANewPageOfItsSourcesEngineAndProfile() {
        var session = TwoSpaceSession();
        var (first, second) = (SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!));
        var (app, engine, binding, workspace, window) = PageHost(session);
        using var disposal = app;
        var (_, source) = LiveTab(app, engine, workspace, window, first);
        var (peek, elsewhere) = (Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenPage(peek, workspace, first, null, window, TransientPresentation.Peek));
        app.Send(new OpenPage(elsewhere, workspace, second, null, window, TransientPresentation.Peek));
        var link = Guid.NewGuid();

        app.Send(new StageLink(peek, source, link, "https://followed.example/"));
        Assert.Equal(new StageNavigation(peek, link, "https://followed.example/"), binding.Commands[^1]);
        Assert.Equal(new StagedLinkElsewhere(elsewhere, source),
            Refusal(app, new StageLink(elsewhere, source, link, "https://followed.example/")));
        var missing = Guid.NewGuid();
        Assert.Equal(new UnknownPage(missing), Refusal(app, new StageLink(missing, source, link, "https://followed.example/")));

        // An engine that creates its page at once, as WebKit does, stages the
        // link in a page that has loaded nothing yet; once the page heads
        // anywhere, it has had its first load.
        app.Report(engine, new PageCreated(peek));
        app.Send(new StageLink(peek, source, link, "https://followed.example/"));
        Assert.Equal(new StageNavigation(peek, link, "https://followed.example/"), binding.Commands[^1]);
        app.Send(new Navigate(peek, "https://followed.example/"));
        Assert.Equal(new StagedLinkElsewhere(peek, source), Refusal(app, new StageLink(peek, source, link, "https://followed.example/")));

        // A link that no longer applies leaves the page where it was.
        app.Drain();
        app.Report(engine, new StagedLinkUnavailable(peek));
        var live = Assert.IsType<PageChanged>(Assert.Single(app.Drain())).Page.Live;
        Assert.Equal((null, false), (live.PendingUrl, live.IsLoading));

        // A link no page loads is forgotten by its source's engine; a source
        // that is gone took its links with it.
        int delivered = binding.Commands.Count;
        app.Send(new DiscardStagedLink(source, link));
        Assert.Equal(new DropStagedLink(link), binding.Commands[^1]);
        app.Send(new DiscardStagedLink(Guid.NewGuid(), link));
        Assert.Equal(delivered + 1, binding.Commands.Count);
    }
}
