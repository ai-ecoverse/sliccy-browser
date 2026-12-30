using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A page whose renderer stopped comes back by the core's budget: a page
/// somebody sees reloads at once, one nobody sees, because no window shows it
/// or the app is in the background, spends nothing and reloads once it is
/// seen, and past the budget the failure stays until the person asks for the
/// page again.
public sealed class PageCrashTests {
    private static PageCrashed Crashed(Guid page) => new(page, "ChromiumTerminationStatus", 3);

    private static int Recoveries(RecordingEngine binding, Guid page) =>
        binding.Commands.Count(command => command == new RecoverPage(page));

    private static readonly DateTimeOffset Start = new(2026, 12, 29, 12, 0, 0, TimeSpan.Zero);

    /// A live page whose tab a window shows.
    private static (CrestApp App, Engine Engine, RecordingEngine Binding, Guid Page) ShownPage(TestClock clock) {
        var (app, engine, binding, page, _, window, space, tab) = LivePage(clock);
        app.Send(new ShowTab(window, space, tab));
        return (app, engine, binding, page);
    }

    /// Stops the page in view until the budget is spent, and asserts that it
    /// reloads each time but the last, which shows the failure.
    private static void AssertFullBudget(CrestApp app, Engine engine, RecordingEngine binding, Guid page) {
        var before = Recoveries(binding, page);
        for (var crash = 1; crash <= ProcessRecoveryAction.MaximumAutomaticReloads; crash++) {
            app.Report(engine, Crashed(page));
            Assert.Equal(before + crash, Recoveries(binding, page));
            Assert.Null(app.Pages.Hosted(page)?.Live.Failure);
        }
        app.Report(engine, Crashed(page));
        Assert.Equal(before + ProcessRecoveryAction.MaximumAutomaticReloads, Recoveries(binding, page));
        Assert.Equal(NavigationError.WebContentProcessStopped, app.Pages.Hosted(page)?.Live.Failure?.Error);
    }

    [Fact]
    public void APageNobodySeesSpendsNothingAndComesBackOnceShown() {
        var (app, engine, binding, page, _, window, space, tab) = LivePage();
        using var disposal = app;
        app.Send(new ShowTab(window, space, null));
        app.Report(engine, new PageStateChanged(page, Showing("https://example.com/", "Example")));
        app.Drain();

        // However often the system ends it out of sight, the page shows no
        // failure and nothing reloads it.
        for (var crash = 0; crash <= ProcessRecoveryAction.MaximumAutomaticReloads; crash++) app.Report(engine, Crashed(page));
        Assert.DoesNotContain(app.Drain(), change => change is PageChanged { Page.Live.Failure: not null });
        Assert.Equal(0, Recoveries(binding, page));

        // Showing nothing brings nothing back; showing the page's tab does, once.
        app.Send(new ShowTab(window, space, null));
        Assert.Equal(0, Recoveries(binding, page));
        app.Send(new ShowTab(window, space, tab));
        app.Send(new ShowTab(window, space, tab));
        Assert.Equal(1, Recoveries(binding, page));

        // That recovery spent nothing either, however often it happens. A page
        // that keeps stopping once shown still ends at the failure, not in a
        // reload loop.
        for (var visit = 0; visit <= ProcessRecoveryAction.MaximumAutomaticReloads; visit++) {
            app.Send(new ShowTab(window, space, null));
            app.Report(engine, Crashed(page));
            app.Send(new ShowTab(window, space, tab));
            Assert.Equal(visit + 2, Recoveries(binding, page));
        }
        AssertFullBudget(app, engine, binding, page);
    }

    [Fact]
    public void AShownPageThatStopsInTheBackgroundComesBackWithTheAppEveryTime() {
        var (app, engine, binding, page) = ShownPage(new TestClock(Start));
        using var disposal = app;
        const int stays = ProcessRecoveryAction.MaximumAutomaticReloads + 2;
        for (var stay = 1; stay <= stays; stay++) {
            app.Send(new ReportAppBackground(InBackground: true));
            // Nothing reloads it there, where the system would end it again.
            app.Report(engine, Crashed(page));
            app.Report(engine, Crashed(page));
            Assert.Equal(stay - 1, Recoveries(binding, page));
            app.Send(new ReportAppBackground(InBackground: false));
            Assert.Equal(stay, Recoveries(binding, page));
            Assert.Null(app.Pages.Hosted(page)?.Live.Failure);
        }
        AssertFullBudget(app, engine, binding, page);
    }

    [Fact]
    public void AStopReportedOnlyAfterTheAppCameBackIsNoCrashInView() {
        var (app, engine, binding, page) = ShownPage(new TestClock(Start));
        using var disposal = app;
        const int stays = ProcessRecoveryAction.MaximumAutomaticReloads + 2;
        for (var stay = 1; stay <= stays; stay++) {
            app.Send(new ReportAppBackground(InBackground: true));
            app.Send(new ReportAppBackground(InBackground: false));
            app.Report(engine, Crashed(page));
            Assert.Equal(stay, Recoveries(binding, page));
            Assert.Null(app.Pages.Hosted(page)?.Live.Failure);
        }
        // Only the first report after a return can be a late one.
        AssertFullBudget(app, engine, binding, page);
    }

    [Fact]
    public void OnlyTimeAliveInViewRenewsTheBudget() {
        var clock = new TestClock(Start);
        var (app, engine, binding, page) = ShownPage(clock);
        using var disposal = app;
        void SpendBudget() {
            for (var crash = 1; crash <= ProcessRecoveryAction.MaximumAutomaticReloads; crash++) app.Report(engine, Crashed(page));
        }

        // Staying alive in view renews it, also when the app leaves after.
        SpendBudget();
        clock.Advance(Page.CrashMemory);
        SpendBudget();
        clock.Advance(Page.CrashMemory);
        app.Send(new ReportAppBackground(InBackground: true));
        app.Report(engine, Crashed(page));
        app.Send(new ReportAppBackground(InBackground: false));
        SpendBudget();
        Assert.Null(app.Pages.Hosted(page)?.Live.Failure);

        // Neither a shorter time in view nor any time in the background does.
        clock.Advance(Page.CrashMemory / 2);
        app.Send(new ReportAppBackground(InBackground: true));
        clock.Advance(Page.CrashMemory * 10);
        app.Report(engine, Crashed(page));
        app.Send(new ReportAppBackground(InBackground: false));
        clock.Advance(Page.CrashMemory / 2);
        app.Report(engine, Crashed(page));
        Assert.Equal(NavigationError.WebContentProcessStopped, app.Pages.Hosted(page)?.Live.Failure?.Error);
    }

    public static TheoryData<string> Platforms => new(DevicePlatform.All.Select(platform => platform.Name));

    [Theory]
    [MemberData(nameof(Platforms))]
    public void AFinishedAutomaticReloadDoesNotRenewTheCrashBudget(string platformName) {
        var fixture = SavedSession();
        var platform = DevicePlatform.All.Single(candidate => candidate.Name == platformName);
        var (app, engine, binding, workspace, window) = PageHost(fixture.Document["session"]!, platform: platform);
        using var disposal = app;
        var page = Guid.NewGuid();
        const string address = "https://example.com/";
        app.Send(new ShowTab(window, fixture.Space, fixture.Tab));
        app.Send(new OpenPage(page, workspace, fixture.Space, fixture.Tab, window));
        app.Report(engine, new PageCreated(page));
        for (var crash = 0; crash <= ProcessRecoveryAction.MaximumAutomaticReloads; crash++) {
            app.Report(engine, new NavigationCommitted(page, address, SameDocument: false));
            app.Report(engine, new PageStateChanged(page, Showing(address, "Example")));
            app.Report(engine, new NavigationFinished(page, address, "Example"));
            app.Report(engine, Crashed(page));
        }

        Assert.Equal(ProcessRecoveryAction.MaximumAutomaticReloads, Recoveries(binding, page));
        Assert.Equal(NavigationError.WebContentProcessStopped, app.Pages.Hosted(page)?.Live.Failure?.Error);
        app.Send(new LoadAddress(page, address));
        app.Report(engine, Crashed(page));
        Assert.Equal(ProcessRecoveryAction.MaximumAutomaticReloads + 1, Recoveries(binding, page));
    }
}
