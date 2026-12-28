using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// What stands in front of a window's tab: what still runs behind it, and
/// what Close closes first, whichever way round the platform names them.
public sealed class CommandFrontTests {
    [Fact]
    public void TheLayoutEditorLetsOnlyItsOwnCommandRunAndCloseGoesNoFurther() {
        using var host = new Host();
        var editing = host.Behind(CommandFront.LayoutEditor);
        Assert.Equal([new PresentLayoutEditor()], host.Run(BrowserCommand.CustomizeLayout, editing));
        Assert.Empty(host.Run(BrowserCommand.NewWindow, editing));
        Assert.Empty(host.Run(BrowserCommand.CloseTabOrWindow, editing));
        Assert.True(host.HasTab);
    }

    [Fact]
    public void ClosePutsThePaletteAwayBeforeWhatIsBehindIt() {
        using var host = new Host();
        Assert.Equal([new DismissPalette()], host.Run(BrowserCommand.CloseTabOrWindow,
            host.Behind(CommandFront.SidebarSelection, CommandFront.Peek, CommandFront.Palette)));
        Assert.True(host.HasTab);
    }

    [Fact]
    public void CloseClosesAPeekAndThenTheSelectionBeforeTheTab() {
        using var host = new Host();
        Assert.Equal([new ClosePeek()], host.Run(BrowserCommand.CloseTabOrWindow,
            host.Behind(CommandFront.SidebarSelection, CommandFront.Peek)));
        Assert.Equal([new CloseSidebarSelection()], host.Run(BrowserCommand.CloseTabOrWindow, host.Behind(CommandFront.SidebarSelection)));
        Assert.True(host.HasTab);

        host.Run(BrowserCommand.CloseTabOrWindow, host.Behind());
        Assert.False(host.HasTab);
    }

    /// Find goes to the Library's search where the page has nothing to find
    /// in, and Close leaves the Library open.
    [Fact]
    public void TheLibrarysSearchTakesFindAndLeavesCloseToTheTab() {
        using var host = new Host();
        Assert.Empty(host.Run(BrowserCommand.FindInPage, host.Behind()));
        Assert.Equal([new PresentFindInPage(null)], host.Run(BrowserCommand.FindInPage, host.Behind(CommandFront.LibrarySearch)));

        host.Run(BrowserCommand.CloseTabOrWindow, host.Behind(CommandFront.LibrarySearch));
        Assert.False(host.HasTab);
    }

    [Fact]
    public void AQuickWindowRunsItsPagesCommandsAndCloseClosesIt() {
        using var host = new Host();
        var quick = host.Behind(CommandFront.QuickWindow);
        Assert.Empty(host.Run(BrowserCommand.ToggleLibrary, quick));
        Assert.Equal([new OpenPrivateWindow(null)], host.Run(BrowserCommand.NewPrivateWindow, quick));
        Assert.Equal([new CloseHostWindow()], host.Run(BrowserCommand.CloseTabOrWindow, quick));
        Assert.True(host.HasTab);
    }

    /// A window showing an open tab beside a saved one, and no page.
    private sealed class Host : IDisposable {
        private readonly TestDevice device;
        private readonly Guid window;
        private readonly Guid space;
        private readonly Guid tab = Guid.NewGuid();

        internal bool HasTab => device.Authority.Current.KnownSpace(space).Tabs.Any(candidate => candidate.Id == tab);

        internal Host() {
            var session = SavedSession().Document["session"]!;
            device = new(session);
            space = SpaceId(session["spaces"]![0]!);
            window = device.Open(space);
            device.Send(new OpenTab(device.Workspace, window, space, tab, new TabContent("https://open.example/", null, "Open"),
                TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        }

        internal CommandContext Behind(params CommandFront[] fronts) => ContextFor(window, inFront: fronts);

        internal IReadOnlyList<PlatformAction> Run(BrowserCommand command, CommandContext context) =>
            PlatformActionsIn(device.Send(new PerformCommand(command, context)));

        public void Dispose() => device.Dispose();
    }
}
