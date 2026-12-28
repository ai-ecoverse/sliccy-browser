using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// Where a drop on a group of buttons puts what is dragged, and what a layout
/// keeps of a group a person placed.
public sealed class LayoutGroupTests {
    #region Static Variables

    private static readonly LayoutEditFacts Facts = new(ColumnGap: LayoutGrid.DesignedGap,
        new LayoutPinRows(Requested: 4, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 0));

    private static readonly BrowserCommand[] Commands = [BrowserCommand.Back, BrowserCommand.Forward, BrowserCommand.ReloadOrStop, BrowserCommand.SharePage,
        BrowserCommand.PrintPage];

    #endregion

    #region Actions - Making

    /// A group of the buttons `names` says, one letter each, divided as `split`
    /// says.
    private static LayoutPiece Group(LayoutSplit split, string names) => new(Guid.NewGuid(), LayoutPieceKind.Actions, Units: 1, Grows: false,
        Actions: new(split, [.. names.Select(name => new LayoutActionCell(Button(name), Commands[name - 'a'], Hides: false))]));

    private static Guid Button(char name) => LayoutFixedIds.Cell(LayoutFixedIds.Compatible(LayoutPart.Of(Commands[name - 'a'])));

    private static string Names(LayoutActions actions) => string.Concat(actions.Cells.Select(cell => (char)('a' + Array.IndexOf(Commands, cell.Command))));

    private static DeviceLayout Changed(CrestApp app, DeviceLayout shown, LayoutEdit edit) =>
        Layout(app.Send(new ChangeDeviceLayout(edit, Facts, shown.Revision)));

    #endregion

    #region Actions - Testing

    [Fact]
    public void EverySpotAGroupOffersLeadsToTheArrangementAndTheOrderItNames() {
        using var app = new CrestApp();
        var frame = new LayoutFrame(100, 20, 86, 92);
        LayoutGroupTarget? Aim(LayoutPiece piece, LayoutPiece dragged, LayoutForm form, bool oneLine, double x, double y, bool mirrored = false) =>
            app.Query(new AimLayoutGroup(piece, mirrored ? frame.Reflected() : frame, form, oneLine, dragged,
                mirrored ? new CarryPoint(frame.X + x * frame.Width, frame.Y + y * frame.Height).Reflected()
                    : new CarryPoint(frame.X + x * frame.Width, frame.Y + y * frame.Height), mirrored, Previous: null)).Target;

        // What a drop at a part of the group makes of it, read in order.
        void Leads(LayoutSplit split, string held, string dragged, double x, double y, LayoutSplit to, string order) {
            foreach (var mirrored in new[] { false, true }) {
                var piece = Group(split, held);
                var button = Group(LayoutSplit.Columns, dragged);
                var target = Aim(piece, button, LayoutForm.Row, oneLine: false, x, y, mirrored);
                Assert.NotNull(target);
                var left = piece.Actions!.Cells.Any(cell => cell.Id == button.Actions!.Cells[0].Id)
                    ? target.Returning(piece, button.Actions!.Cells[0].Id) : piece.Actions.Joined(button.Actions!, target.Index, target.Split);
                Assert.Equal((to, order), (left!.Split, Names(left)));
            }
        }
        Leads(LayoutSplit.Columns, "a", "d", .15, .5, LayoutSplit.Columns, "da");
        Leads(LayoutSplit.Columns, "a", "d", .85, .5, LayoutSplit.Columns, "ad");
        Leads(LayoutSplit.Columns, "a", "d", .5, .1, LayoutSplit.Rows, "da");
        Leads(LayoutSplit.Columns, "a", "d", .5, .9, LayoutSplit.Rows, "ad");
        Leads(LayoutSplit.Columns, "ab", "d", .12, .5, LayoutSplit.Line, "dab");
        Leads(LayoutSplit.Columns, "ab", "d", .5, .5, LayoutSplit.Line, "adb");
        Leads(LayoutSplit.Columns, "ab", "d", .88, .5, LayoutSplit.Line, "abd");
        Leads(LayoutSplit.Columns, "ab", "d", .25, .1, LayoutSplit.LargeLast, "dab");
        Leads(LayoutSplit.Columns, "ab", "d", .25, .9, LayoutSplit.LargeLast, "adb");
        Leads(LayoutSplit.Columns, "ab", "d", .75, .1, LayoutSplit.Columns, "adb");
        Leads(LayoutSplit.Columns, "ab", "d", .75, .9, LayoutSplit.Columns, "abd");
        Leads(LayoutSplit.Rows, "ab", "d", .2, .2, LayoutSplit.LargeBelow, "dab");
        Leads(LayoutSplit.Rows, "ab", "d", .8, .2, LayoutSplit.LargeBelow, "adb");
        Leads(LayoutSplit.Rows, "ab", "d", .2, .8, LayoutSplit.Rows, "adb");
        Leads(LayoutSplit.Rows, "ab", "d", .8, .8, LayoutSplit.Rows, "abd");
        // Two dragged together stay side by side where they can.
        Leads(LayoutSplit.Columns, "a", "cd", .2, .5, LayoutSplit.Line, "cda");
        Leads(LayoutSplit.Columns, "a", "cd", .5, .1, LayoutSplit.LargeBelow, "cda");
        // A button of the group goes back into it wherever it is dropped.
        Leads(LayoutSplit.Columns, "ab", "a", .85, .5, LayoutSplit.Columns, "ba");
        Leads(LayoutSplit.Columns, "ab", "b", .5, .1, LayoutSplit.Rows, "ba");
        Leads(LayoutSplit.Line, "abc", "c", .12, .5, LayoutSplit.Line, "cab");
        // Every one of them goes back where it was, the large one too.
        foreach (var split in LayoutSplit.All)
            foreach (var held in new[] { "ab", "abc", "abcd" })
                foreach (var (name, part) in held.Zip(Group(split, held).Actions!.Parts))
                    Leads(split, held, name.ToString(), part.MidX, part.MidY, split, held);

        // The others keep their places as one leaves, and one takes its room.
        var four = Group(LayoutSplit.Columns, "abcd").Actions!;
        Assert.Equal((LayoutSplit.Rows, "bcd"), (four.Without(Button('a'))!.Split, Names(four.Without(Button('a'))!)));

        // Wherever the pointer is, what is dragged lands under it, the others
        // stay in order, and it stays there while the pointer does.
        var ways = 0;
        foreach (var split in LayoutSplit.All)
            foreach (var held in new[] { "", "a", "ab", "abc" })
                foreach (var (form, oneLine) in new[] { (LayoutForm.Row, false), (LayoutForm.Row, true), (LayoutForm.Rail, false) }) {
                    var piece = Group(split, held);
                    var dragged = Group(LayoutSplit.Columns, "d");
                    var spots = new LayoutGroupSpots(piece.Actions!, dragged.Actions!, form, oneLine).All();
                    Assert.NotEmpty(spots);
                    foreach (var spot in spots) {
                        var target = Aim(piece, dragged, form, oneLine, spot.X, spot.Y);
                        Assert.Equal((spot.Index, spot.Split), (target?.Index, target?.Split));
                        var made = piece.Actions!.Joined(dragged.Actions!, spot.Index, spot.Split)!;
                        Assert.Equal(held, Names(made).Replace("d", ""));
                        var drawn = LayoutCellArrangement.InRun(made.Cells.Count, form, oneLine) ?? made.Arrangement;
                        var room = drawn.Parts[Names(made).IndexOf('d')];
                        Assert.Equal((room.MidX, room.MidY), (spot.X, spot.Y));
                        ways++;
                    }
                }
        Assert.InRange(ways, 100, int.MaxValue);
        // Past its ends, and once it is full, a drop goes beside it.
        Assert.Null(Aim(Group(LayoutSplit.Columns, "ab"), Group(LayoutSplit.Columns, "d"), LayoutForm.Row, false, .02, .5));
        var another = LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.ShowHistory);
        Assert.Null(Aim(Group(LayoutSplit.Columns, "abcd"), another, LayoutForm.Row, false, .5, .5));
    }

    [Fact]
    public void AGroupAPersonPlacedStaysEmptyWhereAGroupMadeOfButtonsGoesBackToAButton() {
        using var directory = new StorageDirectory();
        var group = Guid.NewGuid();
        DeviceLayout kept;
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));
            var before = shown;
            shown = Changed(app, shown, new AddLayoutPiece(LayoutPieceKind.Actions, group));
            shown = Changed(app, shown, new AddLayoutPiece(LayoutPieceKind.Actions, Guid.NewGuid()));
            LayoutActions Held(Guid id) => shown.Pieces().Single(piece => piece.Id == id).Actions!;
            Assert.Equal((0, true), (Held(group).Cells.Count, Held(group).Stays));
            // A window gives neither any room.
            var facts = new WindowFacts(1280, 800, LayoutEdge.StandardSideWidth, SidebarShown: true, SidebarDocked: true, PageOnly: false,
                LayoutGrid.DesignedGap, Drawing);
            Assert.Equal(before.Pieces().Select(piece => piece.Id), shown.InWindow().Pieces().Select(piece => piece.Id));
            Assert.Equivalent(app.Query(new PlaceWindow(before, facts)), app.Query(new PlaceWindow(shown, facts)));
            // Nor a corner made its own to hold only one, which its side keeps.
            var bar = Changed(app, shown, new MoveLayoutPiece(shown.Pieces().Single(piece => piece.Parts.Contains(LayoutPart.Of(BrowserCommand.Back))),
                new LayoutOpenEdgeTarget(LayoutEdge.Bottom)));
            shown = Changed(app, bar, new MoveLayoutPiece(bar.Pieces().Single(piece => piece.Id == group),
                new LayoutCornerTarget(LayoutCorner.BottomLeading, 0)));
            Assert.Equal(LayoutCornerOwner.Own, shown.Corner(LayoutCorner.BottomLeading).Owner);
            Assert.Equivalent(app.Query(new PlaceWindow(bar, facts)), app.Query(new PlaceWindow(shown, facts)));
            // Its buttons come and go, and the last one leaves it standing.
            shown = Changed(app, shown, new JoinLayoutAction(group, BrowserCommand.SharePage, Guid.NewGuid()));
            shown = Changed(app, shown, new RemoveLayoutPiece(Held(group).Cells.Single().Id));
            Assert.Empty(Held(group).Cells);
            shown = Layout(app.Send(new UndoLayoutChange(shown.Revision)));
            Assert.Single(Held(group).Cells);
            shown = Layout(app.Send(new RedoLayoutChange(shown.Revision)));
            // A group made by joining two buttons is a button again once one leaves.
            var library = shown.Pieces().Single(piece => piece.Parts.Contains(LayoutPart.Of(BrowserCommand.ToggleLibrary))).Id;
            shown = Changed(app, shown, new JoinLayoutAction(library, BrowserCommand.SharePage, Guid.NewGuid()));
            Assert.False(Held(library).Stays);
            shown = Changed(app, shown, new RemoveLayoutPiece(shown.Button(BrowserCommand.SharePage)!.Value));
            Assert.False(Held(library).IsGroup);
            kept = shown = Changed(app, shown, new JoinLayoutAction(library, BrowserCommand.SharePage, Guid.NewGuid()));
        }
        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            Assert.Equal(kept.Regions, Layout(relaunched.Send(new AdoptDeviceLayout())).Regions);
        }
        // Only the two placed as groups say so in the store, so a group stored
        // before there were any reads as it did.
        Assert.Equal(2, StoredLayout(directory).Split("\"stays\"").Length - 1);
    }

    [Fact]
    public void APresetKeepsAPersonsGroupsAndStandsWhatTheyLeaveOfItsOwnBesideThem() {
        // `made` holds the three a preset groups as a person left them, each
        // piece in the order it stands, a group with none in it as no name,
        // and `field` what the address field holds; every preset stands them
        // as `stand` says.
        void Stands(string made, string stand, string field = "") {
            var pieces = made.Split(' ').Select(names => names.Length == 0
                ? LayoutPiece.New(Guid.NewGuid(), LayoutPieceKind.Actions) : Group(LayoutSplit.Rows, names)).ToList();
            var today = DeviceLayout.Compatible(DeviceAppearance.Default, 1, WindowButtonsRule.Leading) with { IsCustomized = true };
            var shown = today with {
                Regions = [.. today.Regions.Select(region => region with {
                    Items = [.. region.Items.SelectMany(item => item.Replaced(piece =>
                        piece.Parts.Contains(LayoutPart.Of(BrowserCommand.Back)) ? pieces
                            : piece.Kind != LayoutPieceKind.AddressField ? [piece]
                            : [piece with { Holds = [new(Guid.NewGuid(), BrowserCommand.ShowSiteControls, Leads: false, ShowsOnHover: false),
                                .. field.Select(name => new LayoutHeldButton(Guid.NewGuid(), Commands[name - 'a'], Leads: true, ShowsOnHover: false))] }]))]
                })]
            };
            foreach (var preset in LayoutPreset.All) {
                DeviceLayout Laid(DeviceLayout over) => preset.Layout(LayoutEdge.Leading, 1, over, WindowButtonsRule.Leading);
                var laid = Laid(shown);
                var what = $"{preset.Name}: {made}";
                Assert.True(laid.Problem(WindowButtonsRule.Leading) is null, what);
                var standing = laid.Pieces().Where(piece => piece.Parts.Any(part => Commands.Take(3).Any(command => part == LayoutPart.Of(command)))).ToList();
                Assert.Equal((what, stand), (what, string.Join(' ', standing.Select(piece => Names(piece.Actions!)))));
                // Each group is the one the person made, and each button that
                // stood outside the field the same button.
                Assert.All(pieces.Where(piece => piece.Actions!.Cells.Count > 1), group => Assert.Contains(group, standing));
                Assert.All(standing.SelectMany(piece => piece.Actions!.Cells), cell =>
                    Assert.True(field.Contains((char)('a' + Array.IndexOf(Commands, cell.Command))) || pieces.Any(piece => piece.Actions!.Cells.Contains(cell)), what));
                Assert.DoesNotContain(laid.Pieces(), piece => piece.HoldsNothing);
                // So the preset is what the layout already is, however often it is chosen.
                Assert.True(Laid(laid).ArrangesAlike(laid), what);
            }
        }
        Stands("a b c", "abc");
        Stands("ad b c", "ad bc");
        Stands("a bd c", "ac bd");
        Stands("a b cd", "ab cd");
        Stands("c ab", "ab c");
        Stands("a cb", "a cb");
        Stands("b ac", "ac b");
        Stands("cab", "cab");
        Stands("cabd", "cabd");
        Stands("bd ac", "ac bd");
        Stands("a ce bd", "a bd ce");
        Stands("ad cb", "ad cb");
        Stands("a  bc", "a bc");
        Stands("bc", "a bc", field: "a");
        Stands("b c", "abc", field: "a");
    }

    #endregion
}
