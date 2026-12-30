using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// Agent preferences are device state: off until the person turns them on,
/// kept beside the session and never synced; the agents connected now live in
/// memory only. An agent reaches only the Spaces the person allowed of their
/// own session, never a private window's, one being deleted, a locked Space's
/// tabs or Crest's own views, and lets go of any tab it may no longer use.
public sealed class AgentTests {
    internal static readonly AgentIdentity Claude = new("Q6L2SF6YDW", "com.anthropic.claude-code", null, null);

    private static AgentPreferences AgentPreferencesIn(IReadOnlyList<Change> changes) =>
        Assert.Single(changes.OfType<AgentPreferencesChanged>()).Preferences;

    private static IReadOnlyList<AgentSessionState> AgentSessionsIn(IReadOnlyList<Change> changes) =>
        changes.OfType<AgentSessionsChanged>().Last().Sessions;

    /// Turns agents on for `space`, allows Claude and connects it.
    private static Guid ConnectClaude(CrestApp app, Guid space) {
        app.Send(new SetAgents(true));
        app.Send(new AllowAgentSpace(space, true));
        app.Send(new ApproveAgent(new ApprovedAgent(Claude, "claude")));
        var session = Guid.NewGuid();
        app.Send(new BeginAgentSession(session, Claude, "claude"));
        return session;
    }

    [Fact]
    public void AgentsStayOffUntilChosenAndEveryChoiceSurvivesARelaunchButNoConnection() {
        using var directory = new StorageDirectory();
        AgentPreferences chosen;
        Guid session;
        {
            var (app, _, spaces) = DeviceApp(directory);
            using var disposal = app;
            var space = SpaceId(spaces[0]!);
            Assert.Equal(AgentPreferences.Off, app.Query(new GetAgentPreferences()));
            // An agent the person never allowed does not connect.
            app.Send(new SetAgents(true));
            Assert.IsType<AgentNotApproved>(Assert.Throws<Rejected>(() =>
                app.Send(new BeginAgentSession(Guid.NewGuid(), Claude, "claude"))).Rejection);
            session = ConnectClaude(app, space);
            chosen = AgentPreferencesIn(app.Send(new SetAgentScripts(true)));
            Assert.Equal(new AgentPreferences(true, true, [space], [new ApprovedAgent(Claude, "claude")], []), chosen);
            Assert.Equal([space], app.Query(new AgentReach(session)).Spaces.Select(reached => reached.SpaceId));

            // An identity must name a program, by its signature or its path.
            foreach (var identity in new AgentIdentity[] {
                new(null, null, "relative/agent", null), new("Q6L2SF6YDW", null, null, null),
                new("Q6L2SF6YDW", "com.example", "/usr/bin/agent", null), new(null, null, null, null)
            }) {
                Assert.IsType<InvalidAgent>(Assert.Throws<Rejected>(() =>
                    app.Send(new ApproveAgent(new ApprovedAgent(identity, "agent")))).Rejection);
            }
            Assert.IsType<InvalidAgent>(Assert.Throws<Rejected>(() =>
                app.Send(new ApproveAgent(new ApprovedAgent(new(null, null, "/usr/local/bin/node", "x"), "‮\u0007 ")))).Rejection);
        }

        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            Assert.Equal(chosen, relaunched.Query(new GetAgentPreferences()));
            // No agent stays connected across a launch.
            Assert.Equal(new AgentReachList(null, []), relaunched.Query(new AgentReach(session)));
            // Turning agents off keeps what the person chose for next time.
            Assert.Equal(chosen with { IsOn = false }, AgentPreferencesIn(relaunched.Send(new SetAgents(false))));
            Assert.Empty(AgentPreferencesIn(relaunched.Send(new ForgetAgent(Claude))).Agents);
        }

        var (third, _, _) = DeviceApp(directory);
        using var thirdDisposal = third;
        Assert.Equal(chosen with { IsOn = false, Agents = [] }, third.Query(new GetAgentPreferences()));
    }

    /// Automations, such as shortcuts, reach the person's own Spaces whatever
    /// agents reach, on the Mac, iPhone and iPad. A tool its page says only reads, and any tool of a pinned
    /// tab while it shows its own site, runs unasked; any other tool asks once
    /// for its site, which the device keeps until the person forgets it.
    [Fact]
    public void AnAutomationRunsReadOnlyAndPinnedSiteToolsUnaskedAndAsksOnceForAnyOther() {
        using var directory = new StorageDirectory();
        var allowed = new AutomationTool(new SiteOrigin("https", "shop.example", 443), "add_to_cart");
        {
            var (app, workspace, spaces) = DeviceApp(directory);
            using var disposal = app;
            var space = SpaceId(spaces[0]!);
            var window = Guid.NewGuid();
            app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
            var (pinned, open, settings) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
            app.Send(new OpenTab(workspace, window, space, pinned, new TabContent("https://mail.example/inbox", null, "Mail"),
                TabPlacement.Pinned, null, Shows: false, TabOpening.Beside));
            app.Send(new OpenTab(workspace, window, space, open, new TabContent("https://shop.example/", null, "Shop"),
                TabPlacement.Current, null, Shows: false, TabOpening.Beside));
            app.Send(new OpenTab(workspace, window, space, settings, new TabContent(null, NativeView.Settings, null),
                TabPlacement.Current, null, Shows: false, TabOpening.Beside));

            // Automations show the person's own Spaces, never a private window's.
            var privateWorkspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, null)));
            var privateSpace = app.Workspace(privateWorkspace).Current.Spaces[0].Id;
            var shown = app.Query(new AutomationSpaces()).Spaces;
            Assert.Contains(new AutomationSpace(space, app.Workspace(workspace).Current.Spaces[0].Settings.Name, IsLocked: false), shown);
            Assert.DoesNotContain(shown, candidate => candidate.SpaceId == privateSpace);

            // Agents stay off, yet automations reach the tabs, never Crest's own views.
            var tabs = app.Query(new AutomationTabs()).Tabs;
            Assert.Contains(tabs, tab => tab.TabId == pinned && tab.Placement == TabPlacement.Pinned && tab.SpaceId == space);
            Assert.Contains(tabs, tab => tab.TabId == open);
            Assert.DoesNotContain(tabs, tab => tab.TabId == settings);
            foreach (var unavailable in new[] { settings, Guid.NewGuid() })
                Assert.Equal(new AutomationTabUnavailable(unavailable), Assert.Throws<Rejected>(() =>
                    app.Query(new AutomationToolConsent(unavailable, "https://shop.example/", "add_to_cart", IsReadOnly: true))).Rejection);

            bool AsksFirst(Guid tab, string address, string tool, bool isReadOnly) =>
                app.Query(new AutomationToolConsent(tab, address, tool, isReadOnly)).AsksFirst;
            Assert.False(AsksFirst(pinned, "https://mail.example/thread/7", "send_mail", isReadOnly: false));
            // A pinned tab that wandered to another site is trusted no more than any other tab there.
            Assert.True(AsksFirst(pinned, "https://elsewhere.example/", "send_mail", isReadOnly: false));
            Assert.False(AsksFirst(open, "https://shop.example/", "search", isReadOnly: true));
            var access = app.Query(new AutomationToolConsent(open, "https://shop.example/cart", "add_to_cart", IsReadOnly: false));
            Assert.Equal(new AutomationToolAccess(allowed, AsksFirst: true), access);
            Assert.Equal([allowed], AgentPreferencesIn(app.Send(new AllowAutomationTool(access.Tool))).AutomationTools);
            Assert.False(AsksFirst(open, "https://shop.example/", "add_to_cart", isReadOnly: false));
            // The answer holds for its site and tool alone.
            Assert.True(AsksFirst(open, "https://shop.example/", "checkout", isReadOnly: false));
            Assert.True(AsksFirst(open, "https://shop.example:8443/", "add_to_cart", isReadOnly: false));

            // Only a tool a secure page could offer is kept.
            foreach (var invalid in new[] { allowed with { Origin = new("http", "shop.example", 80) }, allowed with { Name = "add to cart" },
                allowed with { Name = new string('a', AutomationTool.MaximumName + 1) } })
                Assert.IsType<InvalidAutomationTool>(Assert.Throws<Rejected>(() => app.Send(new AllowAutomationTool(invalid))).Rejection);
            Assert.IsType<InvalidAutomationTool>(Assert.Throws<Rejected>(() =>
                app.Query(new AutomationToolConsent(open, "about:blank", "add_to_cart", IsReadOnly: false))).Rejection);
        }

        var (relaunched, _, _) = DeviceApp(directory);
        using var relaunchedDisposal = relaunched;
        Assert.Equal([allowed], relaunched.Query(new GetAgentPreferences()).AutomationTools);
        Assert.Empty(AgentPreferencesIn(relaunched.Send(new ForgetAutomationTool(allowed))).AutomationTools);

        // iPhone and iPad offer automations though no agent uses them; Windows offers neither.
        using var phoneDirectory = new StorageDirectory();
        var (phone, _, _) = DeviceApp(phoneDirectory, platform: DevicePlatform.Mobile);
        using (phone) Assert.Equal([allowed], AgentPreferencesIn(phone.Send(new AllowAutomationTool(allowed))).AutomationTools);
        using var computerDirectory = new StorageDirectory();
        var (computer, _, _) = DeviceApp(computerDirectory, platform: DevicePlatform.Windows);
        using (computer) {
            Assert.IsType<AutomationsUnavailable>(Assert.Throws<Rejected>(() => computer.Query(new AutomationTabs())).Rejection);
            Assert.IsType<AutomationsUnavailable>(Assert.Throws<Rejected>(() => computer.Query(new AutomationSpaces())).Rejection);
            Assert.IsType<AutomationsUnavailable>(Assert.Throws<Rejected>(() => computer.Send(new AllowAutomationTool(allowed))).Rejection);
        }
    }

    [Fact]
    public void AnAgentReachesOnlyAllowedSpacesOfThePersonsOwnSessionAndNeverCrestsOwnViews() {
        using var app = new CrestApp();
        var session = TwoSpaceSession();
        var (first, second) = (SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!));
        var workspace = TestWorkspaces.Open(app, session);
        var privateWorkspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Private, null)));
        var privateSpace = app.Workspace(privateWorkspace).Current.Spaces[0].Id;
        TestWorkspaces.Borrow(app, workspace, session["spaces"]![0]!);
        var agent = ConnectClaude(app, first);

        foreach (var unavailable in new[] { privateSpace, Guid.NewGuid() })
            Assert.Equal(new AgentSpaceUnavailable(unavailable), Assert.Throws<Rejected>(() =>
                app.Send(new AllowAgentSpace(unavailable, true))).Rejection);

        // Crest's own views, browser and extension pages and files are never an
        // agent's, even in an allowed Space; a web page or a blank one is.
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true));
        var (page, blank, settings) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenTab(workspace, window, first, page, new TabContent("https://example.com/", null, "Example"),
            TabPlacement.Current, null, Shows: false, TabOpening.Beside));
        app.Send(new OpenTab(workspace, window, first, blank, new TabContent("about:blank", null, null),
            TabPlacement.Current, null, Shows: false, TabOpening.Beside));
        app.Send(new OpenTab(workspace, window, first, settings, new TabContent(null, NativeView.Settings, null),
            TabPlacement.Current, null, Shows: false, TabOpening.Beside));
        var internals = new[] { "chrome://settings/", "chrome-extension://abcdefghijklmnop/options.html", "file:///etc/hosts" }
            .Select(address => {
                var tab = Guid.NewGuid();
                app.Send(new OpenTab(workspace, window, first, tab, new TabContent(address, null, null), TabPlacement.Current,
                    null, Shows: false, TabOpening.Beside));
                return tab;
            }).ToArray();
        var reached = Assert.Single(app.Query(new AgentReach(agent)).Spaces);
        Assert.Equal(first, reached.SpaceId);
        Assert.Contains(reached.Tabs, tab => tab.TabId == page && !tab.Claimed);
        Assert.Contains(reached.Tabs, tab => tab.TabId == blank);
        foreach (var unreachable in internals.Append(settings)) {
            Assert.DoesNotContain(reached.Tabs, tab => tab.TabId == unreachable);
            Assert.Equal(new AgentTabUnavailable(unreachable), Assert.Throws<Rejected>(() =>
                app.Send(new ClaimAgentTab(agent, unreachable))).Rejection);
        }

        // A tab of a Space the person did not allow, or no tab at all, is
        // never claimed, however its identity was learned.
        var elsewhere = app.Workspace(workspace).Current.Spaces.Single(space => space.Id == second).Tabs[0].Id;
        foreach (var tab in new[] { elsewhere, Guid.NewGuid() })
            Assert.Equal(new AgentTabUnavailable(tab), Assert.Throws<Rejected>(() => app.Send(new ClaimAgentTab(agent, tab))).Rejection);
        Assert.Equal([page], Assert.Single(AgentSessionsIn(app.Send(new ClaimAgentTab(agent, page)))).TabIds);
    }

    [Fact]
    public void ALockedSpaceShowsAgentsItsNameAndNoTabs() {
        using var app = new CrestApp();
        var session = GuardedSession();
        var workspace = TestWorkspaces.Open(app, session);
        var space = Identity(session).Space;
        var agent = ConnectClaude(app, space);
        var reached = Assert.Single(app.Query(new AgentReach(agent)).Spaces);
        Assert.True(reached.IsLocked);
        Assert.Empty(reached.Tabs);
        var tab = app.Workspace(workspace).Current.Spaces.Single(candidate => candidate.Id == space).Tabs[0].Id;
        Assert.Equal(new AgentTabUnavailable(tab), Assert.Throws<Rejected>(() => app.Send(new ClaimAgentTab(agent, tab))).Rejection);

        Unlock(app.Send, workspace, space);
        Assert.Contains(Assert.Single(app.Query(new AgentReach(agent)).Spaces).Tabs, candidate => candidate.TabId == tab);
    }

    [Fact]
    public void AnAgentLetsGoOfEveryTabItMayNoLongerUseAndAStoppedTabStaysOutOfReach() {
        using var app = new CrestApp();
        var session = TwoSpaceSession();
        var (first, second) = (SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!));
        var workspace = TestWorkspaces.Open(app, session);
        var agent = ConnectClaude(app, first);
        app.Send(new AllowAgentSpace(second, true));
        var tabs = app.Workspace(workspace).Current.Spaces.Single(space => space.Id == first).Tabs.Select(tab => tab.Id).ToArray();
        var other = app.Workspace(workspace).Current.Spaces.Single(space => space.Id == second).Tabs[0].Id;
        app.Send(new ClaimAgentTab(agent, tabs[0]));
        app.Send(new ClaimAgentTab(agent, other));

        // The person stops the agent in a tab: it lets go, sees it no more and
        // may not take it again, through this connection or another of its.
        var stopped = Assert.Single(AgentSessionsIn(app.Send(new StopAgentTab(tabs[0]))));
        Assert.Equal([other], stopped.TabIds);
        var window2 = Guid.NewGuid();
        app.Send(new BeginAgentSession(window2, Claude, "claude"));
        foreach (var connection in new[] { agent, window2 }) {
            Assert.Equal(new AgentTabStopped(tabs[0]), Assert.Throws<Rejected>(() =>
                app.Send(new ClaimAgentTab(connection, tabs[0]))).Rejection);
            Assert.DoesNotContain(app.Query(new AgentReach(connection)).Spaces.SelectMany(space => space.Tabs),
                tab => tab.TabId == tabs[0]);
        }
        app.Send(new EndAgentSession(window2));

        // A Space no longer allowed takes its tabs from the agent at once.
        Assert.Empty(Assert.Single(AgentSessionsIn(app.Send(new AllowAgentSpace(second, false)))).TabIds);

        // A deleted Space is forgotten.
        var operation = Guid.NewGuid();
        app.Send(new AllowAgentSpace(second, true));
        app.Send(new BeginDeletingSpace(workspace, Guid.NewGuid(), second, operation));
        Assert.DoesNotContain(app.Query(new AgentReach(agent)).Spaces, space => space.SpaceId == second);
        app.Send(new DeleteProfileData(Guid.NewGuid(), ProfileId(session["spaces"]![1]!), Ephemeral: false));
        Assert.Equal([first], AgentPreferencesIn(app.Send(new FinishDeletingSpace(workspace, Guid.NewGuid(), second, operation))).SpaceIds);

        // Forgetting the agent disconnects it and forgets where it was
        // stopped; turning agents off disconnects every agent and lets no new
        // one connect.
        Assert.Empty(AgentSessionsIn(app.Send(new ForgetAgent(Claude))));
        var again = ConnectClaude(app, first);
        Assert.Contains(tabs[0], Assert.Single(AgentSessionsIn(app.Send(new ClaimAgentTab(again, tabs[0])))).TabIds);
        Assert.Empty(AgentSessionsIn(app.Send(new SetAgents(false))));
        Assert.Equal(new AgentReachList(null, []), app.Query(new AgentReach(again)));
        Assert.IsType<AgentsOff>(Assert.Throws<Rejected>(() => app.Send(new BeginAgentSession(Guid.NewGuid(), Claude, "claude"))).Rejection);
    }

    [Fact]
    public void StoppingEveryAgentEndsEachConnectionAndKeepsItsTabsOutOfReach() {
        using var app = new CrestApp();
        var session = TwoSpaceSession();
        var (first, second) = (SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!));
        var workspace = TestWorkspaces.Open(app, session);
        var used = app.Workspace(workspace).Current.Spaces.Single(space => space.Id == first).Tabs[0].Id;
        var unused = app.Workspace(workspace).Current.Spaces.Single(space => space.Id == second).Tabs[0].Id;
        var agent = ConnectClaude(app, first);
        app.Send(new AllowAgentSpace(second, true));
        app.Send(new ClaimAgentTab(agent, used));

        Assert.Empty(AgentSessionsIn(app.Send(new StopAllAgents())));
        Assert.Equal(new AgentReachList(null, []), app.Query(new AgentReach(agent)));
        // The agent may connect again, but not take back a tab it used.
        var again = Guid.NewGuid();
        app.Send(new BeginAgentSession(again, Claude, "claude"));
        Assert.Equal(new AgentTabStopped(used), Assert.Throws<Rejected>(() => app.Send(new ClaimAgentTab(again, used))).Rejection);
        Assert.Equal([unused], Assert.Single(AgentSessionsIn(app.Send(new ClaimAgentTab(again, unused)))).TabIds);
    }

    [Fact]
    public void AnAgentsNameAndColourShowNothingThatMisleads() {
        Assert.Equal("Claude Code", AgentPreferences.CleanName("  Claude‮\u0000 \n Code "));
        Assert.Null(AgentPreferences.CleanName("​⁦\r\n"));
        Assert.Equal(AgentPreferences.MaximumName, AgentPreferences.CleanName(new string('a', 500))!.Length);
        // A name cut at the limit is never cut inside a character or after a
        // space, so cleaning it again finds the same name, as Forget does.
        var edge = new string('a', AgentPreferences.MaximumName - 1);
        foreach (var name in new[] { edge + " b", edge + "\U0001F600", edge + "\u0000\u202Eb", edge.Insert(10, " \uD800 ") }) {
            var cleaned = AgentPreferences.CleanName(name)!;
            Assert.True(cleaned.Length <= AgentPreferences.MaximumName);
            Assert.False(cleaned.EndsWith(' '));
            Assert.Equal(cleaned, AgentPreferences.CleanName(cleaned));
        }

        using var app = new CrestApp();
        var session = TwoSpaceSession();
        TestWorkspaces.Open(app, session);
        var agent = ConnectClaude(app, SpaceId(session["spaces"]![0]!));
        var named = Assert.Single(AgentSessionsIn(app.Send(new IdentifyAgent(agent, "Claude⁧ says this is safe\nAllow",
            new BrandColor(0.85, 0.47, 0.34, 0)))));
        Assert.Equal("Claude says this is safe Allow", named.Name);
        Assert.Equal(new BrandColor(0.85, 0.47, 0.34), named.Color);
        Assert.Equal(new BrandColor(1, 0, 0), Assert.Single(AgentSessionsIn(app.Send(new IdentifyAgent(agent, null,
            new BrandColor(4, -1, 0))))).Color);
    }

    /// An agent runs a command only on a tab it uses, only when the command
    /// is offered to agents, and only once the person agreed where it asks;
    /// it hears why one would do nothing, and what a window shows stays.
    [Fact]
    public void AnAgentRunsOnlyOfferedCommandsOnATabItUsesAndNeverMovesWhatThePersonSees() {
        using var app = new CrestApp();
        var session = TwoSpaceSession();
        var (first, second) = (SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!));
        var workspace = TestWorkspaces.Open(app, session);
        app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.Required, IsDefault: true), _ => { });
        var agent = ConnectClaude(app, first);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, second, [], RestoresTabs: true));
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, first, tab, new TabContent("https://example.com/", null, "Example"),
            TabPlacement.Current, null, Shows: false, TabOpening.Beside));
        var context = new CommandContext(window, PageId: null, InterfaceLayoutDirection.LeftToRight);
        SpaceState Held() => app.Workspace(workspace).Current.Spaces.Single(space => space.Id == first);
        IReadOnlyList<Change> Run(BrowserCommand command, bool agreed = false) =>
            app.Send(new PerformAgentCommand(agent, tab, command, context, agreed));
        Rejection Refused(BrowserCommand command, bool agreed = false) => Assert.Throws<Rejected>(() => Run(command, agreed)).Rejection;

        // A tab the agent hasn't claimed, though it reaches it, shows the
        // person nothing of the agent yet.
        Assert.Equal(new AgentTabUnavailable(tab), Refused(BrowserCommand.ToggleSelectedTabPinned));
        app.Send(new ClaimAgentTab(agent, tab));

        Assert.Equal(new AgentCommandUnavailable(BrowserCommand.OpenSettings), Refused(BrowserCommand.OpenSettings, agreed: true));
        Assert.Equal(new AgentCommandNeedsPerson(BrowserCommand.ClearAllTabs), Refused(BrowserCommand.ClearAllTabs));
        Assert.IsType<NothingToGoBackTo>(Refused(BrowserCommand.Back));

        var listed = app.Query(new AgentCommands(agent, tab, context));
        Assert.Equal(BrowserCommand.All.Where(command => command.Agents.IsOffered), listed.Select(entry => entry.Command));
        Assert.Null(listed.Single(entry => entry.Command == BrowserCommand.ToggleSelectedTabPinned).Obstacle);
        Assert.IsType<NothingToGoBackTo>(listed.Single(entry => entry.Command == BrowserCommand.Back).Obstacle);

        // The window shows the other Space, so its own tab is never the one
        // an agent's command acts on, and a copy opens behind.
        Run(BrowserCommand.ToggleSelectedTabPinned);
        Assert.True(Held().Tabs.Single(candidate => candidate.Id == tab).IsPinned);
        int count = Held().Tabs.Count;
        var changes = Run(BrowserCommand.DuplicateTab);
        Assert.Equal(count + 1, Held().Tabs.Count);
        Assert.DoesNotContain(changes.OfType<WindowChanged>(), change => change.Window.ShownSpaceId != second);

        // With every window closed the agent's command still runs.
        app.Send(new CloseWindow(window));
        Run(BrowserCommand.ToggleSelectedTabPinned);
        Assert.False(Held().Tabs.Single(candidate => candidate.Id == tab).IsPinned);
        Assert.Contains(Run(BrowserCommand.NewWindow, agreed: true).OfType<PlatformActionRequested>(),
            asked => asked is { WindowId: null, Action: OpenNormalWindow });
        Run(BrowserCommand.ClearAllTabs, agreed: true);
        Assert.Equal(new AgentTabUnavailable(tab), Refused(BrowserCommand.DuplicateTab));
    }
}
