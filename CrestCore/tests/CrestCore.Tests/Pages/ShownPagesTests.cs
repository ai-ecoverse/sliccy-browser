using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A card a window shows has its page, whatever brought it on screen.
public sealed class ShownPagesTests {
    private static (CrestApp App, Engine Engine, RecordingEngine Binding, Guid Workspace, Guid Window, Guid Space, Guid Tab) Start(DevicePlatform platform) {
        var fixture = SavedSession();
        var app = new CrestApp(new AppConfiguration(null, platform));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Open(app, fixture.Document["session"]!);
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, Saved: false, null, fixture.Space, [new ShownTab(fixture.Space, fixture.Tab)], RestoresTabs: true));
        return (app, engine, binding, workspace, window, fixture.Space, fixture.Tab);
    }

    /// A window that closed shows nothing, so letting go of its pages after it opens no other.
    [Fact]
    public void ReleasingAPageAfterItsWindowClosedOpensNoOther() {
        var (app, _, binding, _, window, _, tab) = Start(DevicePlatform.Windows);
        using var disposal = app;
        var page = app.Pages.All.Single(page => page.TabId == tab);
        app.Send(new CloseWindow(window));
        app.Send(new ReleasePage(page.Id, KeepsState: false));
        Assert.Single(binding.Commands, command => command is CreatePage);
    }

    /// A page whose engine lost it reports so outside a turn.
    [Fact]
    public void APageItsEngineClosedForAShownPinnedTabHasAnotherAfterTheReport() {
        var (app, engine, binding, _, _, _, tab) = Start(DevicePlatform.Windows);
        using var disposal = app;
        var page = app.Pages.All.Single(page => page.TabId == tab);
        app.Report(engine, new PageCreationFailed(page.Id));
        app.Drain();
        Assert.True(app.Pages.All.Any(page => page.TabId == tab), string.Join("\n", binding.Commands));
    }
}
