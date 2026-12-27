using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// Where a piece carried over a layout in its editor lands, and what the
/// layout makes of a drop along an edge that is open already.
public sealed class LayoutAimTests {
    #region Static Variables

    private const double Width = 1280;

    #endregion

    #region Actions - Making

    private static DeviceLayout Applied(CrestApp app, LayoutPreset preset) =>
        Layout(app.Send(new ApplyLayoutPreset(preset, Layout(app.Send(new AdoptDeviceLayout())).Revision)));

    private static LayoutPiece Button(BrowserCommand command) => new(Guid.NewGuid(), LayoutPieceKind.Actions, Units: 1, Grows: false,
        Actions: new(LayoutSplit.Columns, [new LayoutActionCell(Guid.NewGuid(), command, Hides: false)]));

    private static LayoutPiece Widgets() => new(Guid.NewGuid(), LayoutPieceKind.Widgets, Units: 1, Grows: false);

    private static DeviceLayout Moved(CrestApp app, DeviceLayout layout, LayoutPiece piece, LayoutTarget target) =>
        app.Query(new EditDeviceLayout(layout, new MoveLayoutPiece(piece, target), EditFacts)).Layout;

    #endregion

    #region Actions - Aiming

    private static LayoutAim Aim(CrestApp app, DeviceLayout layout, LayoutPiece piece, double x, double y, LayoutAim? previous = null,
        LayoutFrame? opened = null, LayoutFrame? spot = null) =>
        app.Query(new AimLayoutPiece(Drawn(layout, Width), piece, Grab: 0, new(x, y), previous, opened, spot));

    private static StandingPiece Stood(StandingLayout standing, DeviceLayout layout, LayoutPieceKind kind) =>
        standing.Pieces.Single(piece => piece.Id == layout.Pieces().Single(held => held.Kind == kind).Id);

    #endregion

    #region Actions - Testing

    [Fact]
    public void AClosedEdgesGripOpensItAndTheControlsTakeThePieceOut() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.Sidebar);
        var standing = app.Query(Drawn(layout, Width));
        var piece = Button(BrowserCommand.PrintPage);
        var closed = standing.Openings.Where(opening => !layout.Region(opening.Edge).IsOpen).ToList();
        Assert.NotEmpty(closed);
        foreach (var opening in closed) {
            var aim = Aim(app, layout, piece, opening.Frame.MidX, opening.Frame.MidY);
            Assert.Equal((new LayoutOpenEdgeTarget(opening.Edge), opening.Edge, null), (aim.Target, aim.Along, aim.Into));
            Assert.True(Moved(app, layout, piece, aim.Target!).Region(opening.Edge).IsOpen);
        }

        // An edge that is open has no grip to aim at.
        var open = standing.Openings.Single(opening => layout.Region(opening.Edge).IsOpen);
        Assert.IsNotType<LayoutOpenEdgeTarget>(Aim(app, layout, piece, open.Frame.MidX, open.Frame.MidY).Target);

        var tray = Aim(app, layout, piece, standing.Tray.MidX, standing.Tray.MidY);
        Assert.Equal((new LayoutTrayTarget(), null, null), (tray.Target, tray.Along, tray.Into));
    }

    [Fact]
    public void AnAimIsNewOnlyWhereThePieceLandsSomewhereElse() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.Sidebar);
        var tray = app.Query(Drawn(layout, Width)).Tray;
        var piece = Widgets();
        var first = Aim(app, layout, piece, tray.MidX, tray.MidY);
        Assert.True(first.IsNew);
        var second = Aim(app, layout, piece, tray.MidX + 5, tray.MidY, first);
        Assert.False(second.IsNew);
        var outside = Aim(app, layout, piece, -200, -200, second);
        Assert.Null(outside.Target);
        Assert.True(outside.IsNew);
        Assert.False(Aim(app, layout, piece, -210, -200, outside).IsNew);
    }

    [Fact]
    public void AnAddressFieldTakesAButtonAtTheEndItIsOverAndNoOtherPiece() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TopBar);
        var field = Stood(app.Query(Drawn(layout, Width)), layout, LayoutPieceKind.AddressField);
        var button = Button(BrowserCommand.PrintPage);
        var starts = Assert.IsType<LayoutFieldTarget>(Aim(app, layout, button, field.Frame.X + field.Frame.Width / 4, field.Frame.MidY).Target);
        Assert.Equal(new LayoutFieldTarget(field.Id, Leads: true, starts.Index), starts);
        var ends = Assert.IsType<LayoutFieldTarget>(Aim(app, layout, button, field.Frame.MidX + field.Frame.Width / 4, field.Frame.MidY).Target);
        Assert.Equal(new LayoutFieldTarget(field.Id, Leads: false, ends.Index), ends);

        // Near its ends a button stands beside it, and so does any other piece
        // from anywhere over it.
        Assert.IsType<LayoutRowTarget>(Aim(app, layout, button, field.Frame.X + 5, field.Frame.MidY).Target);
        Assert.IsType<LayoutRowTarget>(Aim(app, layout, button, field.Frame.MaxX - 5, field.Frame.MidY).Target);
        Assert.IsType<LayoutRowTarget>(Aim(app, layout, Widgets(), field.Frame.X + field.Frame.Width / 4, field.Frame.MidY).Target);
    }

    [Fact]
    public void PastABarsInnerEdgeAPieceStartsARowUntilTheBarHoldsAllItMay() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TopBar);
        var bar = app.Query(Drawn(layout, Width)).Window.Edges.Single(edge => edge.Edge == LayoutEdge.Top).Frame;
        var piece = Widgets();
        var past = Aim(app, layout, piece, bar.MidX, bar.MaxY + 2);
        Assert.Equal(new LayoutNewRowTarget(LayoutEdge.Top, 1), past.Target);

        var two = Moved(app, layout, piece, past.Target!);
        Assert.Equal(LayoutEdge.MaximumBarRows, two.Region(LayoutEdge.Top).Items.Count);
        var taller = app.Query(Drawn(two, Width)).Window.Edges.Single(edge => edge.Edge == LayoutEdge.Top).Frame;
        Assert.Equal(two.Region(LayoutEdge.Top).Items[^1].Id,
            Assert.IsType<LayoutRowTarget>(Aim(app, two, Widgets(), taller.MidX, taller.MaxY + 2).Target).RowId);
    }

    [Fact]
    public void ACornersHandleMakesItOneOfItsOwnWhichThenTakesPiecesInOrder() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TopBar);
        var corner = app.Query(Drawn(layout, Width)).Window.Corners.First(corner => !corner.Owner.HoldsPieces);
        var piece = Button(BrowserCommand.PrintPage);
        var aim = Aim(app, layout, piece, corner.Tip.X, corner.Tip.Y);
        Assert.Equal((new LayoutCornerHandleTarget(corner.Corner), null, corner.Corner), (aim.Target, aim.Along, aim.Into));
        Assert.IsNotType<LayoutCornerHandleTarget>(Aim(app, layout, piece, corner.Tip.X + 21, corner.Tip.Y).Target);

        var own = Moved(app, layout, piece, aim.Target!);
        Assert.Equal(piece.Id, own.Corner(corner.Corner).Items[^1].Pieces().Single().Id);
        var stood = app.Query(Drawn(own, Width)).Window.Corners.Single(each => each.Corner == corner.Corner);
        Assert.Equal(new LayoutCornerTarget(corner.Corner, 0), Aim(app, own, Widgets(), stood.Frame.X + 0.5, stood.Frame.MidY).Target);
    }

    [Fact]
    public void DownASideAPieceGoesBesideALineOrBetweenTwo() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.Sidebar);
        var tabs = Stood(app.Query(Drawn(layout, Width)), layout, LayoutPieceKind.OpenTabs);
        var index = layout.Region(LayoutEdge.Leading).Items.ToList().FindIndex(item => item.Id == tabs.Id);
        var piece = Widgets();
        Assert.Equal(tabs.Id, Assert.IsType<LayoutLineTarget>(Aim(app, layout, piece, tabs.Frame.MidX, tabs.Frame.MidY).Target).ItemId);
        Assert.Equal(index, Assert.IsType<LayoutColumnTarget>(Aim(app, layout, piece, tabs.Frame.MidX, tabs.Frame.Y + 2).Target).Index);
        Assert.Equal(index + 1, Assert.IsType<LayoutColumnTarget>(Aim(app, layout, piece, tabs.Frame.MidX, tabs.Frame.MaxY - 2).Target).Index);
    }

    [Fact]
    public void AButtonOverAnotherJoinsItAndTheSpotItOpensStaysTheOneItPicked() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TopBar);
        var share = layout.Pieces().First(held => held.Actions is { IsGroup: false, Cells: [{ } cell] } && cell.Command == BrowserCommand.SharePage);
        var frame = app.Query(Drawn(layout, Width)).Pieces.Single(stood => stood.Id == share.Id).Frame;
        var piece = Button(BrowserCommand.PrintPage);
        var first = Aim(app, layout, piece, frame.X + frame.Width * 0.85, frame.MidY);
        Assert.Equal(share.Id, Assert.IsType<LayoutGroupTarget>(first.Target).PieceId);
        Assert.Equal(new CarryPoint(0, 0), first.Lead);

        // The spot begins thirty points past the pointer, so the piece aims that
        // much further on, then by what was left of it where the pointer last
        // was, and no further once the pointer got there.
        var spot = new LayoutFrame(first.Pointer.X + 30, frame.Y, frame.Width, frame.Height);
        // The button it joins keeps the half before the spot.
        var opened = frame with { Width = 2 * (spot.X - frame.X) - 4 };
        var aim = first;
        foreach (var (moved, lead) in new[] { (0.0, 30.0), (6, 30), (18, 24), (30, 12), (30, 0) }) {
            aim = Aim(app, layout, piece, first.Pointer.X + moved, first.Pointer.Y, aim, opened, spot);
            Assert.Equal(lead, aim.Lead.X, 6);
            Assert.Equal((first.Target, false), (aim.Target, aim.IsNew));
        }
    }

    [Fact]
    public void APieceSentToAnOpenEdgeGoesAfterAllItHolds() {
        using var app = new CrestApp();
        var layout = Applied(app, LayoutPreset.TopBar);
        var inBar = Widgets();
        var bar = Moved(app, layout, inBar, new LayoutOpenEdgeTarget(LayoutEdge.Top)).Region(LayoutEdge.Top);
        Assert.Equal(layout.Region(LayoutEdge.Top).Items.Count, bar.Items.Count);
        Assert.Equal(inBar.Id, bar.Items[^1].Pieces().Last().Id);

        var downSide = Widgets();
        var side = Moved(app, layout, downSide, new LayoutOpenEdgeTarget(LayoutEdge.Leading)).Region(LayoutEdge.Leading);
        Assert.Equal(layout.Region(LayoutEdge.Leading).Items.Count + 1, side.Items.Count);
        Assert.Equal(downSide.Id, side.Items[^1].Id);
        Assert.Equal(layout.Region(LayoutEdge.Leading).Extent, side.Extent);
    }

    #endregion
}
