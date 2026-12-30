using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// What everything that shows a command draws of it: why it would do nothing,
/// and what it is called now.
public sealed class CommandReadingTests {
    /// What the person can change goes away once they do. What the page's
    /// engine can't do stays, so a button for it never hides.
    [Fact]
    public void AReadingSaysWhyItsCommandWouldDoNothingAndWhetherThatLasts() {
        var session = SavedSession().Document["session"]!;
        using var device = new TestDevice(session);
        device.Register([.. EngineCapability.All.Where(capability => !capability.IsRequired && capability != EngineCapability.Zoom)]);
        var (space, tab) = (SpaceId(session["spaces"]![0]!), Guid.NewGuid());
        var window = device.Open(space);
        device.Send(new OpenTab(device.Workspace, window, space, tab, new TabContent("https://open.example/", null, "Open"),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        var page = device.ShowPage(window, space, tab, Showing("https://open.example/", "Open"));

        var zoom = Read(BrowserCommand.ZoomIn);
        Assert.Equal(new EngineLacksCapability(EngineKind.WebKit, EngineCapability.Zoom), zoom.Obstacle);
        Assert.True(zoom.ObstacleLasts);
        var stop = Read(BrowserCommand.StopLoading);
        Assert.Equal(new PageNotLoading(), stop.Obstacle);
        Assert.False(stop.ObstacleLasts);
        Assert.Null(Read(BrowserCommand.ReloadPage).Obstacle);

        CommandReading Read(BrowserCommand command) => Reading(device, command,
            ContextFor(window) with { PageId = page, PageFacts = new CommandPageFacts(HasDocument: true) });
    }

    [Fact]
    public void PinningIsCalledWhatItWouldDoToTheShownTab() {
        var session = SavedSession().Document["session"]!;
        using var device = new TestDevice(session);
        var (space, tab) = (SpaceId(session["spaces"]![0]!), Guid.NewGuid());
        var window = device.Open(space);
        device.Send(new OpenTab(device.Workspace, window, space, tab, new TabContent("https://open.example/", null, "Open"),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        Assert.Equal((new MenuLabelTitle(MenuLabel.PinTab), false), Pinning());

        device.Send(new TogglePin(device.Workspace, space, tab, window));
        Assert.Equal((new MenuLabelTitle(MenuLabel.UnpinTab), true), Pinning());

        (MenuTitle? Title, bool? IsOn) Pinning() =>
            Reading(device, BrowserCommand.ToggleSelectedTabPinned, ContextFor(window)) is var reading ? (reading.Title, reading.IsOn) : default;
    }

    /// A tab whose page was unloaded still reloads, on a platform that keeps
    /// its tabs' pages itself by asking for the tab's page back.
    [Fact]
    public void ReloadingATabWithoutAPageAsksForItsPageBack() {
        var session = SavedSession().Document["session"]!;
        using var device = new TestDevice(session);
        var (space, tab) = (SpaceId(session["spaces"]![0]!), Guid.NewGuid());
        var window = device.Open(space);
        device.Send(new OpenTab(device.Workspace, window, space, tab, new TabContent("https://open.example/", null, "Open"),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));

        foreach (var command in new[] { BrowserCommand.ReloadPage, BrowserCommand.ReloadFromOrigin }) {
            Assert.Null(Reading(device, command, ContextFor(window)).Obstacle);
            Assert.Equal([new ReloadHostTab(space, tab)], PlatformActionsIn(device.Send(new PerformCommand(command, ContextFor(window)))));
        }
    }

    /// A menu checks what the window has on, and says nothing of it for a
    /// platform that doesn't tell.
    [Fact]
    public void ASwitchIsOnOnlyWhenThePlatformNamesIt() {
        var session = SavedSession().Document["session"]!;
        using var device = new TestDevice(session);
        var window = device.Open(SpaceId(session["spaces"]![0]!));

        Assert.Null(Reading(device, BrowserCommand.ShowHistory, ContextFor(window)).IsOn);
        var showing = ContextFor(window) with { On = [CommandSwitch.Library, CommandSwitch.History] };
        Assert.True(Reading(device, BrowserCommand.ShowHistory, showing).IsOn);
        Assert.False(Reading(device, BrowserCommand.ShowDownloads, showing).IsOn);
        Assert.Null(Reading(device, BrowserCommand.OpenLocation, showing).IsOn);
    }

    private static CommandReading Reading(TestDevice device, BrowserCommand command, CommandContext context) =>
        device.Query(new CommandReadings(context)).Single(reading => reading.Call.Command == command);
}
