using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// How long an answer about a window's layout holds: between the widths it
/// names nothing changes place and every length changes evenly, so a window
/// may draw a resize from one answer, and past either something does.
public sealed class LayoutHoldTests {
    #region Static Variables

    /// How near a range's end counts as inside it, and how far past it as
    /// outside.
    private const double Near = 0.01;
    private const double Past = 0.5;

    /// How far a range without an end is followed.
    private const double Reach = 3000;

    #endregion

    #region Actions - Reading

    /// What stands where in `placed`, and how long everything is.
    private static (string Arrangement, double[] Lengths) Read(WindowPlacement placed) {
        var arrangement = string.Join("; ", placed.Edges.Select(edge =>
                $"{edge.Edge.Name} {edge.Form.Name} {edge.Grid.Count} {edge.Hides} {string.Join(",", edge.Rows.Select(row => string.Join("+", row.Pieces().Select(piece => piece.Kind.Name))))}"))
            + string.Join("; ", placed.Corners.Select(corner => $"{corner.Corner.Name} {corner.Owner.Name}")) + placed.Buttons?.Hides;
        double[] Of(LayoutFrame? frame) => frame is null ? [] : [frame.X, frame.Y, frame.Width, frame.Height];
        return (arrangement, [
            .. placed.Edges.SelectMany(edge => (double[])[.. Of(edge.Frame), edge.Depth, edge.Reserve, edge.Grid.Pitch, edge.StartInset, edge.EndInset, edge.LeadWidth, edge.HeadStartInset, edge.HeadEndInset]),
            .. placed.Corners.SelectMany(corner => Of(corner.Frame)), .. Of(placed.Stage.Page), placed.BarGrid.Pitch,
            .. Of(placed.Buttons?.Frame), .. Of(placed.Buttons?.Band?.Frame), placed.Buttons?.Band?.LeadWidth ?? 0
        ]);
    }

    /// Checks that `ask`, asked at each width, stands the same way and evenly
    /// all through `least` to `most`, which `at` lies in, and no farther.
    /// Returns how many of the two ends it stepped past.
    private static int Check(string what, double at, double least, double most, Func<double, (string Arrangement, double[] Lengths)> ask) {
        Assert.True(least <= at && at <= most, $"{what}: {at} is outside {least} to {most}");
        var (from, to) = (least + Near, Math.Min(most - Near, at + Reach));
        if (to - from < 4 * Near) return 0;
        var (first, last) = (ask(from), ask(to));
        bool Even(double width) {
            var there = ask(width);
            return there.Arrangement == first.Arrangement && there.Lengths.Select((length, index) =>
                    first.Lengths[index] + (last.Lengths[index] - first.Lengths[index]) * (width - from) / (to - from) - length)
                .All(off => Math.Abs(off) < 1e-5);
        }
        foreach (var step in new[] { 0.1, 0.5, 0.81 }) Assert.True(Even(from + (to - from) * step), $"{what}: {at} changes within {least} to {most}");
        var steps = 0;
        if (least > Past) {
            Assert.False(Even(least - Past), $"{what}: {at} holds below {least}");
            steps++;
        }
        if (most < at + Reach) {
            Assert.False(Even(most + Past), $"{what}: {at} holds above {most}");
            steps++;
        }
        return steps;
    }

    /// `layout`, and with a second side open across from the sidebar: a wide
    /// one, a rail, and a wide one whose top corner is its own.
    private static IEnumerable<(string Name, DeviceLayout Layout)> Variants(DeviceLayout layout) {
        yield return ("alone", layout);
        var far = LayoutCorner.All.First(corner => corner.Bar == LayoutEdge.Top && corner.Side != (layout.Sidebar?.Edge ?? LayoutEdge.Leading));
        LayoutRow Row() => new(Guid.NewGuid(), [LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.PrintPage)]);
        DeviceLayout With(double extent, params LayoutItem[] items) => layout with {
            Regions = [.. layout.Regions.Select(region => region.Edge == far.Side ? new LayoutRegion(region.Edge, extent, false, items) : region)]
        };
        yield return ("wide", With(240, Row()));
        yield return ("rail", With(LayoutEdge.RailMinimumWidth));
        if (layout.Region(LayoutEdge.Top).IsOpen)
            yield return ("corner", With(240, Row()) with { Corners = [new(far, LayoutCornerOwner.Own, Row().Items)] });
    }

    #endregion

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void AWindowStandsTheSameWayBetweenTheWidthsItsAnswerHoldsAndNoFarther(bool buttonsInCorner) {
        var steps = 0;
        using var app = new CrestApp(new AppConfiguration(null, buttonsInCorner ? DevicePlatform.Windows : DevicePlatform.Desktop));
        foreach (var onRight in new[] { false, true }) {
            app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, onRight));
            foreach (var preset in LayoutPreset.All) {
                var revision = Layout(app.Send(new AdoptDeviceLayout())).Revision;
                foreach (var (name, layout) in Variants(Layout(app.Send(new ApplyLayoutPreset(preset, revision)))))
                    foreach (var (shows, docks) in new[] { (true, true), (true, false), (false, false) })
                        foreach (var width in new[] { 420.0, 860, 1280 })
                            foreach (var sidebar in new[] { 120.0, 289, 400 }) {
                                WindowPlacement Placed(double window, double side) => app.Query(new PlaceWindow(layout,
                                    new WindowFacts(window, 800, side, shows, docks, PageOnly: false, LayoutGrid.DesignedGap, Drawing)));
                                var hold = Placed(width, sidebar).Hold;
                                var what = $"{preset.Name} {name}, right {onRight}, shown {shows}, docked {docks}, {width} by {sidebar}";
                                steps += Check(what, width, hold.LeastWidth, hold.MostWidth, at => Read(Placed(at, sidebar)));
                                steps += Check(what + " sidebar", sidebar, hold.LeastSidebar, hold.MostSidebar, at => Read(Placed(width, at)));
                            }
            }
        }
        Assert.InRange(steps, 1000, int.MaxValue);
    }

    [Fact]
    public void EachWidthSomethingTurnsAtEndsTheAnswer() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top));
        var layout = Layout(app.Send(new AdoptDeviceLayout()));
        var wide = Variants(layout).Single(variant => variant.Name == "wide").Layout;
        LayoutHold Hold(DeviceLayout shown, double width, double sidebar = 289) => app.Query(new PlaceWindow(shown, new WindowFacts(width, 800,
            sidebar, SidebarShown: true, SidebarDocked: true, PageOnly: false, LayoutGrid.DesignedGap, Drawing))).Hold;

        // The top bar takes a second row just short of the width its row needs,
        // with room beside the buttons to drag the window by.
        Assert.Equal(513.833, Hold(layout, 1280).LeastWidth, 3);
        Assert.Equal(double.PositiveInfinity, Hold(layout, 1280).MostWidth);
        Assert.True(Hold(layout, 513).MostWidth <= 513.834);
        // The sidebar holds six columns from 265.6 to 312.4, and two from 78.3 to 125.1.
        Assert.Equal((265.583, 312.417), Rounded(Hold(layout, 1280)));
        Assert.Equal((78.25, 125.083), Rounded(Hold(layout, 1280, sidebar: 120)));
        // The far side starts to give way where the page reaches its least, by
        // the window's width or the sidebar's, and gives no more as a rail.
        Assert.Equal(289 + 240 + 320, Hold(wide, 1280).LeastWidth);
        Assert.Equal(289 + 240 + 320, Hold(wide, 289 + 240 + 320).LeastWidth);
        Assert.Equal(860 - 240 - 320, Hold(wide, 860).MostSidebar);
        Assert.Equal(289 + LayoutEdge.RailMinimumWidth + 320, Hold(wide, 600).MostWidth);
        static (double, double) Rounded(LayoutHold hold) => (Math.Round(hold.LeastSidebar, 3), Math.Round(hold.MostSidebar, 3));
    }

    [Fact]
    public void ARowFoldsTheSamePiecesBetweenTheWidthsItsAnswerHoldsAndNoFarther() {
        using var app = new CrestApp();
        app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top));
        var row = Layout(app.Send(new AdoptDeviceLayout())).Region(LayoutEdge.Top).Items.OfType<LayoutRow>().Single();
        // Every piece narrows a little, and the last is room that goes first.
        row = row with { Items = [.. row.Items, LayoutPieceKind.FlexibleSpace.Placed(Guid.NewGuid(), inSideColumn: false)] };
        var measures = row.Pieces().Select(piece => new LayoutMeasure(piece.Id, 32, 40, piece.Grows)).ToList();
        LayoutRowPlacement Placed(double width) =>
            app.Query(new PlaceRow(row, width, LayoutGrid.DesignedGap, Folds: true, MoreWidth: 30, KeptInView: [], measures, KeepsInReach: false));
        string Folded(double width) => string.Concat(Placed(width).Spots.Select(spot => spot.IsFolded ? 'f' : spot.IsHidden ? 'h' : 's'));

        var ranges = new HashSet<LayoutHold>();
        for (var width = 1.0; width < 400; width += 7) {
            var hold = Placed(width).Hold;
            ranges.Add(hold);
            Assert.InRange(width, hold.LeastWidth, hold.MostWidth);
            Assert.Equal(Folded(width), Folded(hold.LeastWidth + Near));
            Assert.Equal(Folded(width), Folded(Math.Min(hold.MostWidth, Reach) - Near));
            if (hold.LeastWidth > Near) Assert.NotEqual(Folded(width), Folded(hold.LeastWidth - Near));
            if (hold.MostWidth < Reach) Assert.NotEqual(Folded(width), Folded(hold.MostWidth + Near));
        }
        // One range for each piece that goes, and one for the row with all of them.
        Assert.Equal(row.Items.Count + 1, ranges.Count);
    }
}
