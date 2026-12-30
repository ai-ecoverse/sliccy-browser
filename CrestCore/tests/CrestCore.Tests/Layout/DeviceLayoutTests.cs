using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// A window's layout is device state: it follows today's settings until the
/// person customizes it, survives a relaunch, refuses a stale or broken edit,
/// never drops a conditional piece, and keeps whatever a later build added.
public sealed class DeviceLayoutTests {
    /// `layout` with its top bar holding a row of `pieces` added to the end.
    private static DeviceLayout WithTopRow(DeviceLayout layout, params LayoutItem[] pieces) => layout with {
        Regions = [.. layout.Regions.Select(region => region.Edge == LayoutEdge.Top
            ? region with { Extent = region.Items.Count + 1, Items = [.. region.Items, new LayoutRow(Guid.NewGuid(), pieces)] }
            : region)]
    };

    /// `layout` with each piece down its sides that `kind` names made into what `change` makes of it.
    private static DeviceLayout WithSidePiece(DeviceLayout layout, LayoutPieceKind kind, Func<LayoutPiece, LayoutPiece> change) =>
        layout with {
            Regions = [.. layout.Regions.Select(region => region with {
                Items = [.. region.Items.Select(item => item is LayoutPiece piece && piece.Kind == kind ? change(piece) : item)]
            })]
        };

    /// `layout` with each piece that `kind` names, in a row or not, made into what `change` makes of it.
    private static DeviceLayout WithPiece(DeviceLayout layout, LayoutPieceKind kind, Func<LayoutPiece, LayoutPiece> change) {
        LayoutItem Changed(LayoutItem item) => item switch {
            LayoutPiece piece when piece.Kind == kind => change(piece),
            LayoutRow row => row with { Items = [.. row.Items.Select(Changed)] },
            _ => item
        };
        return layout with { Regions = [.. layout.Regions.Select(region => region with { Items = [.. region.Items.Select(Changed)] })] };
    }

    [Fact]
    public void TheLayoutFollowsTodaysSettingsUntilItIsCustomizedAndACustomizedLayoutSurvivesARelaunch() {
        using var directory = new StorageDirectory();
        DeviceLayout customized;
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var compatible = Layout(app.Send(new AdoptDeviceLayout()));
            Assert.False(compatible.IsCustomized);
            Assert.Null(compatible.Problem(WindowButtonsRule.Leading));
            Assert.Empty(compatible.Region(LayoutEdge.Top).Items);

            var onTop = Layout(app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top)));
            Assert.Single(onTop.Region(LayoutEdge.Top).Items);
            Assert.Null(onTop.Problem(WindowButtonsRule.Leading));

            var spacer = new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, 1, true);
            // Down the side, the pinned tabs take two columns and the open tabs a larger share.
            var sized = WithSidePiece(WithSidePiece(WithTopRow(onTop, spacer), LayoutPieceKind.PinnedTabs, piece => piece with { Breadth = 2 }),
                LayoutPieceKind.OpenTabs, piece => piece with { Weight = 3 });
            // The field holds Back at its start and, at its end, the Site Controls and Copy Link on hover.
            LayoutHeldButton[] holds = [
                new(Guid.NewGuid(), BrowserCommand.Back, Leads: true, ShowsOnHover: false),
                new(Guid.NewGuid(), BrowserCommand.ShowSiteControls, Leads: false, ShowsOnHover: false),
                new(Guid.NewGuid(), BrowserCommand.CopyPageLink, Leads: false, ShowsOnHover: true)
            ];
            var holding = WithPiece(sized, LayoutPieceKind.AddressField, piece => piece with { Holds = holds });
            // A button the field holds is placed: the layout may not place it again.
            Assert.Equal(LayoutProblem.RepeatedPiece, holding.Problem(WindowButtonsRule.Leading));
            var placedBack = holding.Pieces().Single(piece => piece.Parts.Contains(LayoutPart.Of(BrowserCommand.Back)));
            holding = WithPiece(holding, LayoutPieceKind.Actions, piece =>
                piece.Id == placedBack.Id ? LayoutPiece.Running(piece.Id, BrowserCommand.ShowDownloads) : piece);
            customized = Layout(app.Send(new ReviseDeviceLayout(holding, onTop.Revision)));
            Assert.Equal(2, customized.Pieces().Single(piece => piece.Kind == LayoutPieceKind.PinnedTabs).Breadth);
            Assert.Equal(holds, customized.Pieces().Single(piece => piece.Kind == LayoutPieceKind.AddressField).Holds);
            Assert.True(customized.IsCustomized);
            Assert.Equal(onTop.Revision + 1, customized.Revision);

            // A customized layout no longer follows the settings.
            Assert.Empty(app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Sidebar)).OfType<DeviceLayoutChanged>());
        }
        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            Assert.Equal(customized, Layout(relaunched.Send(new AdoptDeviceLayout())));
            var reset = Layout(relaunched.Send(new ResetDeviceLayout(customized.Revision)));
            Assert.False(reset.IsCustomized);
            Assert.Equal(customized.Revision + 1, reset.Revision);
        }
    }

    [Fact]
    public void TodaysSettingsAndTheTopBarPresetKeepTheWindowButtonsWhereTheyStoodOnEitherSide() {
        using var app = new CrestApp();
        foreach (var onRight in new[] { false, true }) {
            app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, onRight));
            // Resetting the layout also puts the address bar back in the sidebar.
            app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top));
            var todays = Layout(app.Send(new AdoptDeviceLayout()));
            var preset = Layout(app.Send(new ApplyLayoutPreset(LayoutPreset.TopBar, todays.Revision)));
            foreach (var layout in new[] { todays, preset }) {
                Assert.Null(layout.Problem(WindowButtonsRule.Leading));
                // With the address bar on top, the buttons stay in the window's left
                // corner: at the head of a sidebar there, or else at the top bar's start.
                var holder = layout.Region(onRight ? LayoutEdge.Top : LayoutEdge.Leading);
                var head = Assert.IsType<LayoutRow>(holder.Items[0]);
                Assert.Equal(LayoutPieceKind.WindowButtons, Assert.IsType<LayoutPiece>(head.Items[0]).Kind);
            }
            app.Send(new ResetDeviceLayout(preset.Revision));
        }
    }

    [Fact]
    public void EveryPresetIsALayoutTheDeviceKeepsOnEitherSideOnEveryPlatform() {
        // A device arranged by touch has starting layouts of its own.
        foreach (var platform in DevicePlatform.All.Where(platform => !platform.ArrangesByTouch)) {
            using var app = new CrestApp(new AppConfiguration(null, platform));
            foreach (var onRight in new[] { false, true }) {
                app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, onRight));
                foreach (var preset in LayoutPreset.All) {
                    var shown = Layout(app.Send(new AdoptDeviceLayout()));
                    var applied = Layout(app.Send(new ApplyLayoutPreset(preset, shown.Revision)));
                    Assert.True(applied.IsCustomized);
                    Assert.Null(applied.Problem(platform.WindowButtons));
                    var kinds = applied.Pieces().Select(piece => piece.Kind).ToList();
                    Assert.All(DeviceLayout.Required(platform.WindowButtons), kind => Assert.Contains(kind, kinds));
                    // A piece the preset places again stays the same piece, so a
                    // window moves it rather than making it again.
                    static ILookup<LayoutPart, Guid> Placed(DeviceLayout layout) => layout.Pieces()
                        .SelectMany(piece => piece.Parts.Select(part => (part, piece.Id))).ToLookup(placed => placed.part, placed => placed.Id);
                    var before = Placed(shown);
                    Assert.All(Placed(applied).Where(placed => before.Contains(placed.Key)), placed => Assert.Equal(before[placed.Key].First(), placed.First()));
                }
            }
        }
    }

    [Fact]
    public void AStaleOrBrokenLayoutIsRefusedAndNothingChanges() {
        using var app = new CrestApp();
        var shown = Layout(app.Send(new AdoptDeviceLayout()));
        var pieces = shown.Pieces().ToList();
        Assert.IsType<LayoutOutdated>(Assert.Throws<Rejected>(() => app.Send(new ReviseDeviceLayout(shown, shown.Revision + 3))).Rejection);

        // Removing the open tabs or Software Update, or placing a second address
        // field, breaks a rule.
        var withoutTabs = shown with {
            Regions = [.. shown.Regions.Select(region => region with {
                Items = [.. region.Items.Where(item => item is not LayoutPiece { Kind: var kind } || kind != LayoutPieceKind.OpenTabs)]
            })]
        };
        var refused = Assert.Throws<Rejected>(() => app.Send(new ReviseDeviceLayout(withoutTabs, shown.Revision)));
        Assert.Equal(LayoutProblem.MissingOpenTabs, Assert.IsType<LayoutRefused>(refused.Rejection).Problem);
        var withoutUpdate = shown with {
            Regions = [.. shown.Regions.Select(region => region with {
                Items = [.. region.Items.Where(item => item is not LayoutPiece { Kind: var kind } || kind != LayoutPieceKind.Widgets)]
            })]
        };
        Assert.Equal(LayoutProblem.MissingWidgets, app.Query(new CheckDeviceLayout(withoutUpdate)).Problem);
        var twoFields = WithTopRow(shown, new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.AddressField, 6, true));
        Assert.Equal(LayoutProblem.RepeatedPiece, app.Query(new CheckDeviceLayout(twoFields)).Problem);

        // A spacer ahead of the window buttons pushes them off the top edge.
        var spacerFirst = WithTopRow(shown, new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, 1, true));
        var side = spacerFirst.Region(LayoutEdge.Leading);
        var moved = spacerFirst with {
            Regions = [.. spacerFirst.Regions.Select(region => region.Edge == LayoutEdge.Leading
                ? region with { Items = [new LayoutRow(Guid.NewGuid(), [LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.NewTab)]), .. side.Items] }
                : region)]
        };
        Assert.Equal(LayoutProblem.WindowButtonsPlace, app.Query(new CheckDeviceLayout(moved)).Problem);
        Assert.Equal(shown, Layout(app.Send(new AdoptDeviceLayout())));
    }

    [Fact]
    public void ACornerGivenToItsBarOrToItselfSurvivesARelaunchAndHoldsPiecesOnlyAsItsOwn() {
        using var directory = new StorageDirectory();
        DeviceLayout kept;
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));
            var topBar = Layout(app.Send(new ApplyLayoutPreset(LayoutPreset.TopBar, shown.Revision)));
            var side = topBar.Region(LayoutEdge.Leading);
            var lights = (LayoutRow)side.Items[0];
            var buttons = lights.Items[0];

            // The window buttons stand in a top corner of its own, and the top
            // bar runs across the other.
            var cornered = WithLeading(topBar, region => region with {
                Items = [new LayoutRow(lights.Id, [.. lights.Items.Skip(1)]), .. region.Items.Skip(1)]
            }) with {
                Corners = [
                    new(LayoutCorner.TopLeading, LayoutCornerOwner.Own, [buttons]),
                    new(LayoutCorner.BottomLeading, LayoutCornerOwner.Bar, []),
                    new(LayoutCorner.TopTrailing, LayoutCornerOwner.Side, [])
                ]
            };
            kept = Layout(app.Send(new ReviseDeviceLayout(cornered, topBar.Revision)));
            Assert.Equal(LayoutCornerOwner.Own, kept.Corner(LayoutCorner.TopLeading).Owner);
            Assert.Equal(buttons, Assert.Single(kept.Corner(LayoutCorner.TopLeading).Items));
            // A corner its side holds isn't kept apart, nor one beside a
            // closed bar, which goes back to its side.
            Assert.Equal(LayoutCornerOwner.Side, kept.Corner(LayoutCorner.BottomLeading).Owner);
            Assert.Single(kept.Corners);

            // Only a corner of its own holds pieces, between an open side and
            // an open bar.
            var held = kept with { Corners = [.. kept.Corners, new(LayoutCorner.BottomTrailing, LayoutCornerOwner.Bar, [LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.NewTab)])] };
            Assert.Equal(LayoutProblem.CornerPlace, app.Query(new CheckDeviceLayout(held)).Problem);
            var beside = kept with {
                Corners = [.. kept.Corners, new(LayoutCorner.TopTrailing, LayoutCornerOwner.Own, [LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.NewTab)])]
            };
            Assert.Equal(LayoutProblem.CornerPlace, app.Query(new CheckDeviceLayout(beside)).Problem);

            // A side whose top corner its bar runs across no longer reaches
            // the window's top, so its buttons would stand below the bar.
            var under = topBar with { Corners = [new(LayoutCorner.TopLeading, LayoutCornerOwner.Bar, [])] };
            Assert.Equal(LayoutProblem.WindowButtonsPlace, app.Query(new CheckDeviceLayout(under)).Problem);
            Assert.Equal(LayoutProblem.MissingEdge, app.Query(new CheckDeviceLayout(kept with { Corners = [.. kept.Corners, kept.Corners[0]] })).Problem);
            AwaitStored(app, directory, stored => stored?.Contains("\"corners\"", StringComparison.Ordinal) == true);
        }
        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            Assert.Equal(kept, Layout(relaunched.Send(new AdoptDeviceLayout())));
        }
    }

    [Fact]
    public void ABarKeepsARowItHoldsNothingInAndAConditionalOnlyBar() {
        using var app = new CrestApp();
        var shown = Layout(app.Send(new AdoptDeviceLayout()));
        var update = shown.Pieces().Single(piece => piece.Kind == LayoutPieceKind.Widgets);
        var withoutUpdate = shown with {
            Regions = [.. shown.Regions.Select(region => region with {
                Items = [.. region.Items.Where(item => item.Id != update.Id)]
            })]
        };
        var conditional = WithTopRow(withoutUpdate, update with { Units = LayoutPieceKind.Widgets.Bar!.Standard }, new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, 1, true));
        var draft = conditional with {
            Regions = [.. conditional.Regions.Select(region => region.Edge == LayoutEdge.Bottom
                ? region with { Extent = 1, Items = [new LayoutRow(Guid.NewGuid(), [])] }
                : region)]
        };
        var kept = Layout(app.Send(new ReviseDeviceLayout(draft, shown.Revision)));
        var empty = Assert.Single(kept.Region(LayoutEdge.Bottom).Items);
        Assert.Empty(((LayoutRow)empty).Items);
        Assert.Equal(1, kept.Region(LayoutEdge.Bottom).Extent);
        var bar = Assert.Single(kept.Region(LayoutEdge.Top).Items);
        Assert.Contains(((LayoutRow)bar).Items, item => item.Id == update.Id);
    }

    [Fact]
    public void ALayoutKeepsWhatALaterBuildAddedAndALaterShapeIsNeverOverwritten() {
        using var memory = new CrestApp();
        var shown = Layout(memory.Send(new AdoptDeviceLayout())) with { IsCustomized = true };
        var later = Guid.NewGuid();

        // A later build adds a piece this build does not know, an edge and a member.
        var document = JsonNode.Parse(DeviceLayoutDocument.Write(shown, DeviceLayoutItems.None, kept: null, WindowButtonsRule.Leading)!)!.AsObject();
        var leading = document["regions"]!.AsArray().First(region => (string?)region!["edge"] == "leading")!;
        leading["items"]!.AsArray().Add(new JsonObject { ["id"] = later.ToString(), ["kind"] = "weather", ["city"] = "Lisbon" });
        document["regions"]!.AsArray().Add(new JsonObject { ["edge"] = "notch", ["items"] = new JsonArray() });
        document["theme"] = "dusk";
        var written = document.ToJsonString();

        var read = DeviceLayoutDocument.Read(written, WindowButtonsRule.Leading).Layout!;
        // A region marked to hide with the sidebar keeps the mark.
        var marked = shown with {
            Regions = [.. shown.Regions.Select(region => region.Edge == LayoutEdge.Top ? region with { HidesWithSidebar = true } : region)]
        };
        Assert.True(DeviceLayoutDocument.Read(DeviceLayoutDocument.Write(marked, DeviceLayoutItems.None, kept: null, WindowButtonsRule.Leading)!, WindowButtonsRule.Leading).Layout!
            .Region(LayoutEdge.Top).HidesWithSidebar);
        var kept = Assert.Single(read.Region(LayoutEdge.Leading).Items.OfType<LayoutKeptItem>());
        Assert.Equal(later, kept.Id);
        Assert.Null(read.Problem(WindowButtonsRule.Leading));

        // A kept item cannot stand ahead of the window buttons either.
        var side = read.Region(LayoutEdge.Leading);
        var first = read with {
            Regions = [.. read.Regions.Select(region => region.Edge == LayoutEdge.Leading
                ? region with { Items = [kept, .. side.Items.Where(item => item.Id != later)] }
                : region)]
        };
        Assert.Equal(LayoutProblem.WindowButtonsPlace, first.Problem(WindowButtonsRule.Leading));

        // Saving a moved layout over it gives back what this build did not read.
        var moved = read with {
            Regions = [.. read.Regions.Select(region => region.Edge == LayoutEdge.Leading
                ? region with { Items = [side.Items[0], kept, .. side.Items.Skip(1).Where(item => item.Id != later)] }
                : region)]
        };
        var rewritten = DeviceLayoutDocument.Write(moved, DeviceLayoutDocument.Read(written, WindowButtonsRule.Leading).Items, written, WindowButtonsRule.Leading);
        Assert.Contains("Lisbon", rewritten, StringComparison.Ordinal);
        Assert.Contains("notch", rewritten, StringComparison.Ordinal);
        Assert.Contains("dusk", rewritten, StringComparison.Ordinal);
        Assert.Equal(later, DeviceLayoutDocument.Read(rewritten, WindowButtonsRule.Leading).Layout!.Region(LayoutEdge.Leading).Items[1].Id);

        using var directory = new StorageDirectory();
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var adopted = Layout(app.Send(new AdoptDeviceLayout()));
            app.Send(new ReviseDeviceLayout(adopted, adopted.Revision));
        }
        using (var store = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadWrite))
            store.Execute("UPDATE device_layout SET document = json_set(document, '$.schema', 2)");
        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            var future = Layout(relaunched.Send(new AdoptDeviceLayout()));
            Assert.True(future.IsReadOnly);
            Assert.False(future.IsCustomized);
            Assert.IsType<LayoutReadOnly>(Assert.Throws<Rejected>(() => relaunched.Send(new ResetDeviceLayout(future.Revision))).Rejection);
        }
    }

    /// `layout` with `edit` made to its leading side.
    private static DeviceLayout WithLeading(DeviceLayout layout, Func<LayoutRegion, LayoutRegion> edit) => layout with {
        Regions = [.. layout.Regions.Select(region => region.Edge == LayoutEdge.Leading ? edit(region) : region)]
    };

    /// A customized layout in the store whose root, leading side, first row
    /// and its first piece carry a member a later build added, with a piece
    /// this build does not know in that row and an edge it does not know.
    private static (Guid Weather, Guid Back) SeedLaterBuild(StorageDirectory directory) {
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));
            app.Send(new ReviseDeviceLayout(WithTopRow(shown, new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, 1, true)), shown.Revision));
        }
        var weather = Guid.NewGuid();
        var document = JsonNode.Parse(StoredLayout(directory))!.AsObject();
        document["theme"] = "dusk";
        var leading = document["regions"]!.AsArray().First(region => (string?)region!["edge"] == "leading")!.AsObject();
        leading["tint"] = "amber";
        var row = leading["items"]!.AsArray()[0]!.AsObject();
        row["label"] = "lights";
        var first = row["row"]!.AsArray()[0]!.AsObject();
        first["glow"] = true;
        row["row"]!.AsArray().Add(new JsonObject { ["id"] = weather.ToString(), ["kind"] = "weather", ["city"] = "Lisbon" });
        row["row"]!.AsArray().First(Runs(BrowserCommand.Back))!["hint"] = "hold";
        var top = document["regions"]!.AsArray().First(region => (string?)region!["edge"] == "top")!["items"]!.AsArray();
        top[^1]!["label"] = "bar";
        top[^1]!["row"]!.AsArray()[0]!["glow"] = true;
        document["regions"]!.AsArray().Add(new JsonObject { ["edge"] = "notch", ["items"] = new JsonArray() });
        StoreLayout(directory, document.ToJsonString());
        var back = DeviceLayoutDocument.Read(StoredLayout(directory), WindowButtonsRule.Leading).Layout!.Pieces().First(piece => piece.Parts.Contains(LayoutPart.Of(BrowserCommand.Back))).Id;
        return (weather, back);
    }

    /// Whether a stored item is the button that runs `command`.
    private static Func<JsonNode?, bool> Runs(BrowserCommand command) =>
        item => (string?)item!["cells"]?[0]!["command"] == command.Name;

    private static void AssertLaterBuildKept(string stored, Guid weather) {
        var document = JsonNode.Parse(stored)!.AsObject();
        Assert.Equal("dusk", (string?)document["theme"]);
        var leading = document["regions"]!.AsArray().First(region => (string?)region!["edge"] == "leading")!.AsObject();
        Assert.Equal("amber", (string?)leading["tint"]);
        var row = leading["items"]!.AsArray()[0]!.AsObject();
        Assert.Equal("lights", (string?)row["label"]);
        Assert.True((bool?)row["row"]!.AsArray()[0]!["glow"]);
        var kept = Assert.Single(row["row"]!.AsArray(), item => (string?)item!["id"] == weather.ToString())!;
        Assert.Equal("Lisbon", (string?)kept["city"]);
        Assert.Equal("hold", (string?)row["row"]!.AsArray().First(Runs(BrowserCommand.Back))!["hint"]);
        var top = document["regions"]!.AsArray().First(region => (string?)region!["edge"] == "top")!["items"]!.AsArray();
        Assert.Equal("bar", (string?)top[^1]!["label"]);
        Assert.True((bool?)top[^1]!["row"]!.AsArray()[0]!["glow"]);
        Assert.Contains(document["regions"]!.AsArray(), region => (string?)region!["edge"] == "notch");
    }

    [Fact]
    public void AnEditKeepsWhatALaterBuildAddedToEveryRecordItSaves() {
        using var directory = new StorageDirectory();
        var (weather, _) = SeedLaterBuild(directory);
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));
            Assert.True(shown.IsCustomized);
            app.Send(new ReviseDeviceLayout(WithLeading(shown, region => region with { Extent = 300 }), shown.Revision));
        }
        AssertLaterBuildKept(StoredLayout(directory), weather);
        Assert.Equal(300, DeviceLayoutDocument.Read(StoredLayout(directory), WindowButtonsRule.Leading).Layout!.Region(LayoutEdge.Leading).Extent);
    }

    [Fact]
    public void ASaveKeepsALaterBuildsSplitValueAndCommandOfAButton() {
        using var directory = new StorageDirectory();
        SeedLaterBuild(directory);
        JsonObject Actions(params JsonNode[] cells) =>
            new() { ["id"] = Guid.NewGuid().ToString(), ["kind"] = "actions", ["units"] = 1, ["cells"] = new JsonArray(cells) };
        JsonObject Cell(string command) => new() { ["id"] = Guid.NewGuid().ToString(), ["command"] = command };
        var (later, split, valued) = (Actions(Cell("foldTime"), Cell("reopenClosedTab")), Actions(Cell("printPage"), Cell("exportPDF")), Actions(Cell("printPage")));
        later["cells"]![0]!["argument"] = "noon";
        later["cells"]![0]!["hides"] = true;
        split["split"] = "stacked";
        valued["cells"]![0]!["argument"] = "color";
        var held = new JsonObject {
            ["id"] = Guid.NewGuid().ToString(),
            ["kind"] = "actions",
            ["command"] = "foldTime",
            ["leads"] = true,
            ["onHover"] = false
        };
        // As an earlier build kept the field's own.
        var siteControls = new JsonObject {
            ["id"] = Guid.NewGuid().ToString(),
            ["kind"] = "siteControls",
            ["leads"] = false,
            ["onHover"] = false
        };
        var document = JsonNode.Parse(StoredLayout(directory))!.AsObject();
        var items = document["regions"]!.AsArray();
        var row = items.First(region => (string?)region!["edge"] == "top")!["items"]!.AsArray()[^1]!["row"]!.AsArray();
        foreach (var piece in new[] { later, split, valued }) row.Add(piece.DeepClone());
        var field = items.SelectMany(region => region!["items"]!.AsArray()).SelectMany(item => item!["row"] is JsonArray inner ? inner.ToArray() : [item])
            .First(piece => (string?)piece!["kind"] == "addressField")!;
        field["holds"] = new JsonArray(siteControls, held.DeepClone());
        StoreLayout(directory, document.ToJsonString());
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));
            // The later command keeps its button in its group, as one this build can't name.
            Assert.True(shown.IsCustomized);
            Assert.Null(shown.Problem(WindowButtonsRule.Leading));
            var placed = ((LayoutRow)shown.Region(LayoutEdge.Top).Items[^1]).Items;
            var cell = placed.OfType<LayoutPiece>().Single(piece => piece.Actions is not null).Actions!.Cells[0];
            Assert.Null(cell.Command);
            Assert.True(cell.Hides);
            Assert.Equal([(string)split["id"]!, (string)valued["id"]!], placed.OfType<LayoutKeptItem>().Select(item => item.Id.ToString()));
            // Taken out of its group, it is still what the store held.
            var beside = new LayoutRowTarget(LayoutEdge.Top, shown.Region(LayoutEdge.Top).Items[^1].Id, placed.Count);
            app.Send(new ChangeDeviceLayout(new TakeOutLayoutAction(cell.Id, Guid.NewGuid(), beside), EditFacts, shown.Revision));
        }
        var saved = JsonNode.Parse(StoredLayout(directory))!["regions"]!.AsArray();
        var kept = saved.First(region => (string?)region!["edge"] == "top")!["items"]!.AsArray()[^1]!["row"]!.AsArray();
        Assert.True(JsonNode.DeepEquals(later["cells"]![0], kept[^1]!["cells"]!.AsArray().Single()));
        Assert.True(JsonNode.DeepEquals(later["cells"]![1], kept.Single(piece => (string?)piece!["id"] == (string?)later["id"])!["cells"]!.AsArray().Single()));
        Assert.True(JsonNode.DeepEquals(split, kept.Single(piece => (string?)piece!["id"] == (string?)split["id"])));
        Assert.True(JsonNode.DeepEquals(valued, kept.Single(piece => (string?)piece!["id"] == (string?)valued["id"])));
        Assert.Contains(held.ToJsonString(), StoredLayout(directory), StringComparison.Ordinal);
    }

    [Fact]
    public void AKeptItemComesBackWholeAfterASaveLeftItOutAndNoOtherItemTakesItsPlace() {
        using var directory = new StorageDirectory();
        var (weather, back) = SeedLaterBuild(directory);
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));

            // Leaving the item out saves without it; giving it back saves it whole.
            var without = WithLeading(shown, region => region with {
                Items = [((LayoutRow)region.Items[0]) with { Items = [.. ((LayoutRow)region.Items[0]).Items.Where(item => item.Id != weather)] },
                    .. region.Items.Skip(1)]
            });
            var left = Layout(app.Send(new ReviseDeviceLayout(without, shown.Revision)));
            AwaitStored(app, directory, stored => !stored.Contains("Lisbon", StringComparison.Ordinal));
            var given = Layout(app.Send(new ReviseDeviceLayout(shown, left.Revision)));
            AwaitStored(app, directory, stored => DeviceLayoutDocument.Read(stored, WindowButtonsRule.Leading).Layout!.Revision == given.Revision);
            AssertLaterBuildKept(StoredLayout(directory), weather);

            // An item this device never held, or a piece that takes a kept
            // item's identity, is refused.
            var current = Layout(app.Send(new AdoptDeviceLayout()));
            var stranger = WithTopRow(current, new LayoutKeptItem(Guid.NewGuid()));
            Assert.Equal(LayoutProblem.UnknownKeptItem,
                Assert.IsType<LayoutRefused>(Assert.Throws<Rejected>(() => app.Send(new ReviseDeviceLayout(stranger, current.Revision))).Rejection).Problem);
            var retyped = current with {
                Regions = [.. current.Regions.Select(region => region with {
                    Items = [.. region.Items.Select(item => item is LayoutRow row
                        ? row with { Items = [.. row.Items.Select(inner => inner.Id == back ? new LayoutKeptItem(back) : inner.Id == weather
                            ? LayoutPiece.Running(weather, BrowserCommand.Back) : inner)] }
                        : item)]
                })]
            };
            Assert.Equal(LayoutProblem.UnknownKeptItem,
                Assert.IsType<LayoutRefused>(Assert.Throws<Rejected>(() => app.Send(new ReviseDeviceLayout(retyped, current.Revision))).Rejection).Problem);

            // A reset leaves the saved edges in place, so they can be taken back.
            var reset = Layout(app.Send(new ResetDeviceLayout(current.Revision)));
            Assert.False(reset.IsCustomized);
            AwaitStored(app, directory, stored => DeviceLayoutDocument.Read(stored, WindowButtonsRule.Leading).Layout!.Revision == reset.Revision);
            AssertLaterBuildKept(StoredLayout(directory), weather);
        }
        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            var reset = Layout(relaunched.Send(new AdoptDeviceLayout()));
            Assert.False(reset.IsCustomized);
            var restored = DeviceLayoutDocument.Read(StoredLayout(directory), WindowButtonsRule.Leading).Layout! with { IsCustomized = true };
            relaunched.Send(new ReviseDeviceLayout(restored, reset.Revision));
        }
        AssertLaterBuildKept(StoredLayout(directory), weather);
    }

    [Fact]
    public void AnEditBegunBeforeTheSettingsChangedTheLayoutIsRefusedAsOutdated() {
        using var app = new CrestApp();
        var sidebar = Layout(app.Send(new AdoptDeviceLayout()));
        var onTop = Layout(app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top)));
        Assert.True(onTop.Revision > sidebar.Revision);
        Assert.IsType<LayoutOutdated>(Assert.Throws<Rejected>(() => app.Send(new ReviseDeviceLayout(sidebar, sidebar.Revision))).Rejection);

        // A setting the layout does not follow publishes no new layout.
        Assert.Empty(app.Send(new SetAppearanceNumber(AppearanceNumber.CornerRadius, 14)).OfType<DeviceLayoutChanged>());
        Assert.Equal(onTop, Layout(app.Send(new AdoptDeviceLayout())));
    }

    [Fact]
    public void ADamagedLayoutReadsAsTodaysSettingsAndTheNextSaveKeepsItsBytes() {
        string[] damaged = [
            """{"schema":1,"schema":1,"revision":4,"customized":true,"regions":[]}""",
            """{"schema":1,"revision":4,"customized":true,"regions":[]}""",
            "{not json",
            """{"schema":"one","revision":4}""",
            """{"schema":1,"revision":2,"regions":[{"edge":"leading","items":[]},{"edge":"leading","items":[],"mark":1}]}""",
            """{"schema":1,"revision":2,"regions":[{"edge":"top","items":[{"id":"nope","kind":"back","mark":1}]}]}""",
            $$"""{"schema":1,"revision":2,"regions":[{"edge":"top","items":[{"id":"{{Guid.NewGuid()}}","kind":"weather","row":"x"}]}]}""",
            """{"schema":1,"revision":9223372036854775807}""",
            """{"schema":1,"revision":1,"regions":[{"edge":"\uD800","items":[]}]}""",
            // An item that is both a row and a kind, or a row that is null.
            $$"""{"schema":1,"revision":2,"regions":[{"edge":"top","items":[{"id":"{{Guid.NewGuid()}}","kind":"weather","row":[],"city":"Porto"}]}]}""",
            $$"""{"schema":1,"revision":2,"regions":[{"edge":"top","items":[{"id":"{{Guid.NewGuid()}}","kind":"weather","row":null}]}]}""",
            // A piece nested so deep that moving it into a row would take the
            // document past what it reads.
            $$"""{"schema":1,"revision":2,"regions":[{"edge":"top","items":[{"id":"{{Guid.NewGuid()}}","kind":"back","deep":{{new string('[', 505) + new string(']', 505)}}}]}]}"""
        ];
        foreach (var document in damaged) {
            using var directory = new StorageDirectory();
            {
                var (app, _, _) = DeviceApp(directory);
                using var disposal = app;
                app.Send(new AdoptDeviceLayout());
            }
            StoreLayout(directory, document);
            {
                var (relaunched, _, _) = DeviceApp(directory);
                using var disposal = relaunched;
                var shown = Layout(relaunched.Send(new AdoptDeviceLayout()));
                Assert.False(shown.IsCustomized);
                Assert.False(shown.IsReadOnly);
                Assert.Null(shown.Problem(WindowButtonsRule.Leading));
                relaunched.Send(new ReviseDeviceLayout(shown, shown.Revision));
            }
            var stored = JsonNode.Parse(StoredLayout(directory))!.AsObject();
            Assert.Equal(document, (string?)stored["replaced"]);
            Assert.True(DeviceLayoutDocument.Read(stored.ToJsonString(), WindowButtonsRule.Leading).Layout!.IsCustomized);
        }

        // A later shape is read no further than its schema and revision.
        var later = """{"schema":7,"revision":9,"customized":true,"regions":"elsewhere"}""";
        var future = DeviceLayoutDocument.Read(later, WindowButtonsRule.Leading).Layout!;
        Assert.True(future.IsReadOnly);
        Assert.Equal(9, future.Revision);
        Assert.Empty(DeviceLayoutDocument.Read(later, WindowButtonsRule.Leading).Items.Kept);
    }

    [Fact]
    public void EdgesAreCheckedAsTheyComeAndEverySizeAndCountHasItsLimit() {
        using var app = new CrestApp();
        var shown = Layout(app.Send(new AdoptDeviceLayout()));

        var twoLeading = shown with { Regions = [.. shown.Regions, new LayoutRegion(LayoutEdge.Leading, 0, false, [])] };
        Assert.Equal(LayoutProblem.MissingEdge, app.Query(new CheckDeviceLayout(twoLeading)).Problem);
        Assert.Equal(LayoutProblem.MissingEdge,
            Assert.IsType<LayoutRefused>(Assert.Throws<Rejected>(() => app.Send(new ReviseDeviceLayout(twoLeading, shown.Revision))).Rejection).Problem);
        var noBottom = shown with { Regions = [.. shown.Regions.Where(region => region.Edge != LayoutEdge.Bottom)] };
        Assert.Equal(LayoutProblem.MissingEdge, app.Query(new CheckDeviceLayout(noBottom)).Problem);

        var growingWidget = WithTopRow(shown, LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.SharePage) with { Units = 2, Grows = true });
        Assert.Equal(LayoutProblem.SizeOutOfRange, app.Query(new CheckDeviceLayout(growingWidget)).Problem);
        var growingButton = WithTopRow(shown, LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.NewTab) with { Units = 1, Grows = true });
        Assert.Equal(LayoutProblem.SizeOutOfRange, app.Query(new CheckDeviceLayout(growingButton)).Problem);
        var crowded = WithTopRow(shown, [.. Enumerable.Range(0, 13).Select(_ => new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, 1, true))]);
        Assert.Equal(LayoutProblem.TooManyPieces, app.Query(new CheckDeviceLayout(crowded)).Problem);

        // An address field that names its buttons keeps the Site Controls unless they stand elsewhere.
        var bare = WithPiece(shown, LayoutPieceKind.AddressField, piece => piece with { Holds = [] });
        Assert.Equal(LayoutProblem.MissingSiteRoute, app.Query(new CheckDeviceLayout(bare)).Problem);
    }

    [Fact]
    public void APieceOrRowALaterSaveGivesBackKeepsWhatALaterBuildAddedToIt() {
        using var directory = new StorageDirectory();
        var (weather, back) = SeedLaterBuild(directory);
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));

            // Back leaves its row and the top bar's row leaves with its last piece.
            var withoutBack = WithLeading(shown, region => region with {
                Items = [((LayoutRow)region.Items[0]) with { Items = [.. ((LayoutRow)region.Items[0]).Items.Where(item => item.Id != back)] },
                    .. region.Items.Skip(1)]
            });
            var without = withoutBack with {
                Regions = [.. withoutBack.Regions.Select(region => region.Edge == LayoutEdge.Top ? region with { Extent = 0, Items = [] } : region)]
            };
            var left = Layout(app.Send(new ReviseDeviceLayout(without, shown.Revision)));
            AwaitStored(app, directory, stored => !stored.Contains("\"hint\"", StringComparison.Ordinal));
            var undone = Layout(app.Send(new ReviseDeviceLayout(shown, left.Revision)));
            AwaitStored(app, directory, stored => DeviceLayoutDocument.Read(stored, WindowButtonsRule.Leading).Layout!.Revision == undone.Revision);
            AssertLaterBuildKept(StoredLayout(directory), weather);
        }
        {
            var (relaunched, _, _) = DeviceApp(directory);
            using var disposal = relaunched;
            var shown = Layout(relaunched.Send(new AdoptDeviceLayout()));
            relaunched.Send(new ReviseDeviceLayout(WithLeading(shown, region => region with { Extent = 320 }), shown.Revision));
        }
        AssertLaterBuildKept(StoredLayout(directory), weather);
    }

    [Fact]
    public void ALaterBuildsLayoutIsNeverWrittenOverHoweverItReads() {
        var deep = new string('[', 70) + new string(']', 70);
        var deeper = new string('[', 600) + new string(']', 600);
        string[] later = [
            $$"""{"schema":7,"revision":3,"customized":true,"regions":{{deep}}}""",
            """{"schema":7,"revision":"third","regions":"elsewhere"}""",
            // Deeper than this build reads, its schema first or after its body,
            // or broken off after naming its schema.
            $$"""{"schema":7,"revision":"third","regions":{{deeper}}}""",
            $$"""{"regions":{{deeper}},"schema":7,"revision":3}""",
            """{"schema":7,"revision":3,"regions":[[[""",
            // A name that doesn't decode, before or after the schema.
            """{"schema":7,"revision":8,"\uD800":0}""",
            """{"\uD800":0,"schema":7,"revision":8}"""
        ];
        foreach (var document in later) {
            using var directory = new StorageDirectory();
            {
                var (app, _, _) = DeviceApp(directory);
                using var disposal = app;
                app.Send(new AdoptDeviceLayout());
            }
            StoreLayout(directory, document);
            {
                var (relaunched, _, _) = DeviceApp(directory);
                using var disposal = relaunched;
                var shown = Layout(relaunched.Send(new AdoptDeviceLayout()));
                Assert.True(shown.IsReadOnly);
                relaunched.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top));
                Assert.IsType<LayoutReadOnly>(Assert.Throws<Rejected>(() =>
                    relaunched.Send(new ReviseDeviceLayout(shown, shown.Revision))).Rejection);
            }
            Assert.Equal(document, StoredLayout(directory));
            Assert.Equal(document, DeviceLayoutDocument.Write(DeviceLayout.Compatible(DeviceAppearance.Default, 9, WindowButtonsRule.Leading) with { IsCustomized = true },
                DeviceLayoutItems.None, document, WindowButtonsRule.Leading));
        }
    }

    [Fact]
    public void ALayoutAtItsLastRevisionTakesNoMoreChanges() {
        using var directory = new StorageDirectory();
        SeedLaterBuild(directory);
        var last = JsonNode.Parse(StoredLayout(directory))!.AsObject();
        last["revision"] = 9_007_199_254_740_991;
        StoreLayout(directory, last.ToJsonString());
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var shown = Layout(app.Send(new AdoptDeviceLayout()));
            Assert.True(shown.IsCustomized);
            Assert.IsType<LayoutReadOnly>(Assert.Throws<Rejected>(() =>
                app.Send(new ReviseDeviceLayout(WithLeading(shown, region => region with { Extent = 300 }), shown.Revision))).Rejection);
            Assert.IsType<LayoutReadOnly>(Assert.Throws<Rejected>(() => app.Send(new ResetDeviceLayout(shown.Revision))).Rejection);
            app.Send(new ChooseAddressBarPlacement(AddressBarPlacement.Top));
        }
        var (relaunched, _, _) = DeviceApp(directory);
        using var relaunch = relaunched;
        var reopened = Layout(relaunched.Send(new AdoptDeviceLayout()));
        Assert.True(reopened.IsCustomized);
        Assert.Equal(9_007_199_254_740_991, reopened.Revision);
        // A revision past the last is never written, over a document or none.
        var past = reopened with { Revision = DeviceLayout.MaximumRevision + 1 };
        Assert.Null(DeviceLayoutDocument.Write(past, DeviceLayoutItems.None, null, WindowButtonsRule.Leading));
        Assert.Equal(StoredLayout(directory), DeviceLayoutDocument.Write(past, DeviceLayoutItems.None, StoredLayout(directory), WindowButtonsRule.Leading));
    }

    [Fact]
    public void AnIdentityAnotherKindTookInBetweenGetsItsOwnFieldsBack() {
        using var directory = new StorageDirectory();
        var (weather, back) = SeedLaterBuild(directory);
        var (app, _, _) = DeviceApp(directory);
        using var disposal = app;
        var shown = Layout(app.Send(new AdoptDeviceLayout()));
        var retyped = WithLeading(shown, region => region with {
            Items = [((LayoutRow)region.Items[0]) with {
                Items = [.. ((LayoutRow)region.Items[0]).Items.Select(item =>
                    item.Id == back ? (LayoutItem)LayoutPiece.Running(back, BrowserCommand.SharePage) : item)]
            }, .. region.Items.Skip(1)]
        });
        var share = Layout(app.Send(new ReviseDeviceLayout(retyped, shown.Revision)));
        AwaitStored(app, directory, stored => !stored.Contains("\"hint\"", StringComparison.Ordinal));
        var restored = Layout(app.Send(new ReviseDeviceLayout(shown, share.Revision)));
        AwaitStored(app, directory, stored => DeviceLayoutDocument.Read(stored, WindowButtonsRule.Leading).Layout!.Revision == restored.Revision);
        AssertLaterBuildKept(StoredLayout(directory), weather);
    }

    [Fact]
    public void APieceOutsideItsUnitsIsRefused() {
        using var app = new CrestApp();
        var shown = Layout(app.Send(new AdoptDeviceLayout()));
        Assert.Equal(LayoutProblem.SizeOutOfRange,
            app.Query(new CheckDeviceLayout(WithTopRow(shown, LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.SharePage) with { Units = -1, Grows = false }))).Problem);
        Assert.Equal(LayoutProblem.SizeOutOfRange,
            app.Query(new CheckDeviceLayout(WithTopRow(shown, new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, -5, true)))).Problem);
        Assert.Equal(LayoutProblem.UnknownKeptItem,
            app.Query(new CheckDeviceLayout(WithTopRow(shown, new LayoutKeptItem(Guid.NewGuid())))).Problem);
        // Only a piece down a wide side takes part of its width, never fewer columns than its kind narrows to.
        Assert.Equal(LayoutProblem.SizeOutOfRange,
            app.Query(new CheckDeviceLayout(WithTopRow(shown, new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.FlexibleSpace, 1, true, 2)))).Problem);
        Assert.Equal(LayoutProblem.SizeOutOfRange,
            app.Query(new CheckDeviceLayout(WithSidePiece(shown, LayoutPieceKind.OpenTabs, piece => piece with { Breadth = 3 }))).Problem);
        Assert.Equal(LayoutProblem.SizeOutOfRange,
            app.Query(new CheckDeviceLayout(WithSidePiece(shown, LayoutPieceKind.OpenTabs, piece => piece with { Weight = 4 }))).Problem);
        // Along a bar, a piece with a two-row form takes both rows, and no other number of them.
        var widgets = shown.Pieces().Single(piece => piece.Kind == LayoutPieceKind.Widgets);
        var unplaced = shown with {
            Regions = [.. shown.Regions.Select(region => region with { Items = [.. region.Items.Where(item => item.Id != widgets.Id)] })]
        };
        var spanning = widgets with { Units = 5, Breadth = LayoutEdge.MaximumBarRows };
        Assert.Null(app.Query(new CheckDeviceLayout(WithTopRow(unplaced, spanning))).Problem);
        Assert.Equal(LayoutProblem.SizeOutOfRange,
            app.Query(new CheckDeviceLayout(WithTopRow(unplaced, spanning with { Breadth = 3 }))).Problem);
    }
}
