using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// How narrow a sidebar goes: by its edge in the window and in the layout
/// editor alike.
public sealed class SidebarWidthTests {
    [Theory]
    [InlineData(false, 2)]
    [InlineData(false, 4)]
    [InlineData(false, 8)]
    [InlineData(true, 8)]
    public void TheEditorTakesTheSidebarAsNarrowAsItsEdgeDoes(bool onWindows, double gap) {
        using var app = onWindows ? new CrestApp(new AppConfiguration(null, DevicePlatform.Windows)) : new CrestApp();
        var layout = Layout(app.Send(new AdoptDeviceLayout()));
        foreach (var preset in LayoutPreset.All) {
            layout = Layout(app.Send(new ApplyLayoutPreset(preset, layout.Revision)));
            if (layout.Sidebar is not { } sidebar) continue;
            var floor = app.Query(new MeasureLayout(layout, gap)).Sides.Single(side => side.Edge == sidebar.Edge).DragFloor;
            var wide = app.Query(new MeasureEdgeStops(layout, sidebar.Edge, EditFacts with { ColumnGap = gap })).Stops
                .Select(stop => stop.Depth).Where(depth => !LayoutEdge.IsRailWidth(depth) && depth > 0).ToList();
            Assert.Equal(floor, wide[0]);
            Assert.InRange(floor, LayoutEdge.SidebarMinimumWidth, LayoutEdge.SidebarMaximumWidth);
            Assert.Equal(LayoutEdge.SidebarMaximumWidth, wide[^1]);
            Assert.Equal(wide.Distinct().Order(), wide);
        }
    }

    [Fact]
    public void ASidebarOfFourColumnsGoesToTheLeastWidth() {
        using var app = new CrestApp();
        var layout = Layout(app.Send(new AdoptDeviceLayout()));
        layout = Layout(app.Send(new ApplyLayoutPreset(LayoutPreset.TopBar, layout.Revision)));
        var stops = app.Query(new MeasureEdgeStops(layout, layout.Sidebar!.Edge, EditFacts with { ColumnGap = 4 })).Stops;
        Assert.Equal([164, 184], stops.Select(stop => stop.Depth).Take(2));
    }
}
