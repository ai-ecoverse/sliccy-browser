using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// What a screen shows of the bar, and that what it hides, what a later build
/// wrote and what a person takes back all stay as they were.
public sealed class BarLayoutTests {
    /// A phone, 402 points wide with its margins, and the outer screen of a
    /// folding one, which has a column beside the bar.
    private static readonly BarFacts Phone = new(RowWidth: 382);
    private static readonly BarFacts Folded = new(RowWidth: 362, ColumnRoom: 6);

    private static readonly IReadOnlyList<BarPiece> CrestRow = [BarPiece.Back, BarPiece.Forward, BarPiece.Address, BarPiece.Tabs];

    private static CrestApp App(StorageDirectory directory) => DeviceApp(directory, platform: DevicePlatform.Mobile).App;

    /// The bar `intent` leaves the device with, as the one change it made.
    private static BarLayout Bar(CrestApp app, BarLayoutIntent intent) => app.Send(intent).OfType<BarLayoutChanged>().Single().Layout;

    private static BarLayout Edited(CrestApp app, BarLayout shown, BarFacts facts, BarEdit edit) =>
        Bar(app, new ChangeBarLayout(edit, facts, shown.Revision));

    private static string StoredBar(StorageDirectory directory) {
        using var store = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadOnly);
        return store.KeptBar()!;
    }

    private static void StoreBar(StorageDirectory directory, string document) {
        using var store = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadWrite);
        store.Execute($"INSERT OR REPLACE INTO device_bar(id, document) VALUES(0, '{document}')");
    }

    /// Each width with how many places it leaves for buttons and what the bar
    /// has no room for, in the order it goes.
    public static TheoryData<BarFacts, int, string> Widths => new() {
        { new(RowWidth: 355), 3, "reload" },
        { Phone, 3, "" },
        { new(RowWidth: 420), 4, "" },
        { new(RowWidth: 446, ColumnRoom: 6), 4, "" },
        { Folded, 3, "reload" },
        { new(RowWidth: 300), 2, "reload forward" },
        { Phone with { TextScale = 1.35 }, 3, "reload" },
        { Phone with { TextScale = 1.6 }, 2, "reload forward" },
        { Phone with { TextScale = 2 }, 1, "reload forward back" },
        { Phone with { SplitRoom = 114 }, 1, "reload forward back" },
        { Phone with { SideRoom = 6 }, 6, "" },
        { Phone with { SideRoom = 5 }, 5, "reload" }
    };

    [Theory]
    [MemberData(nameof(Widths))]
    public void ABarGivesUpItsLeastButtonsForTheRoomTheSitesNameKeeps(BarFacts facts, int places, string gaveWay) {
        using var directory = new StorageDirectory();
        using var app = App(directory);
        var shown = Bar(app, new AdoptBarLayout());
        var fitted = app.Query(new FitBar(shown, facts));
        var standing = fitted.Before.Count + fitted.After.Count
            + (facts.SideRoom is null ? 0 : 1 + (fitted.Lead is null ? 0 : 1) + (fitted.Trail is null ? 0 : 1));
        Assert.Equal(places, standing + fitted.FreeInRow);
        Assert.Equal(gaveWay, string.Join(' ', fitted.GaveWay.Select(piece => piece.Name)));
        // It passes to the column where there is one, and the editor offers
        // whatever shows nowhere.
        Assert.All(fitted.GaveWay, piece => Assert.Contains(piece, facts.ColumnRoom > 0 ? fitted.Column : fitted.Unplaced));
        Assert.Equal(CrestRow, shown.Row);
        Assert.Equal(BarPiece.Reload, shown.Trail);
    }

    [Fact]
    public void AnEditKeepsWhatTheWidthHides() {
        using var directory = new StorageDirectory();
        using var app = App(directory);
        var narrow = new BarFacts(RowWidth: 300);
        var shown = Bar(app, new AdoptBarLayout());
        Assert.Equal([BarPiece.Back], app.Query(new FitBar(shown, narrow)).Before);
        var moved = Edited(app, shown, narrow, new PutInRow(BarPiece.Back, Before: null));
        Assert.Equal([BarPiece.Forward, BarPiece.Address, BarPiece.Tabs, BarPiece.Back], moved.Row);
        Assert.Equal(BarPiece.Reload, moved.Trail);
        // At an end of the address, the two change places.
        var swapped = Edited(app, moved, Phone, new PutInAddress(BarPiece.Back, BarAddressEnd.Trail));
        Assert.Equal([BarPiece.Forward, BarPiece.Address, BarPiece.Tabs, BarPiece.Reload], swapped.Row);
        Assert.Equal(BarPiece.Back, swapped.Trail);
        // The address is always there, in the row.
        Assert.Empty(app.Send(new ChangeBarLayout(new TakeOutOfBar(BarPiece.Address), Phone, swapped.Revision)));
    }

    [Fact]
    public void AFullBarRefusesAButtonAndAFoldingPhonesColumnTakesIt() {
        using var directory = new StorageDirectory();
        using var app = App(directory);
        var shown = Bar(app, new AdoptBarLayout());
        var added = new AddToBar(BarPiece.Downloads);
        Assert.True(app.Query(new EditBar(shown, added, Phone)).IsFull);
        Assert.IsType<BarIsFull>(Assert.Throws<Rejected>(() => app.Send(new ChangeBarLayout(added, Phone, shown.Revision))).Rejection);
        // The wider bar of a larger phone has a place, before Tabs.
        Assert.Equal([BarPiece.Back, BarPiece.Forward, BarPiece.Address, BarPiece.Downloads, BarPiece.Tabs],
            app.Query(new EditBar(shown, added, new(RowWidth: 420))).Layout.Row);

        var folded = Edited(app, shown, Folded, added);
        Assert.Equal(CrestRow, folded.Row);
        Assert.Equal(BarPiece.Downloads, folded.Column[^1]);
        // Reload passed there for want of room, so the column is full too.
        Assert.Equal(0, app.Query(new FitBar(folded, Folded)).FreeInColumn);
        Assert.True(app.Query(new EditBar(folded, new PutInColumn(BarPiece.Library, Before: null), Folded)).IsFull);
        // A bar moved from Settings, out of sight, is never too full.
        Assert.Equal(BarEdge.Top, Bar(app, new ChangeBarLayout(new MoveBar(BarEdge.Top), Facts: null, folded.Revision)).Edge);
    }

    /// The column's buttons by name, with a bar where a new piece of glass
    /// begins.
    private static string Glass(CrestApp app, BarLayout bar) {
        var fitted = app.Query(new FitBar(bar, new(RowWidth: 446, ColumnRoom: 6)));
        return string.Join(" ", fitted.Column.Select(piece => fitted.ColumnStarts.Contains(piece) ? "| " + piece.Name : piece.Name));
    }

    [Fact]
    public void AButtonInTheColumnSharesTheGlassItIsPutOn() {
        using var directory = new StorageDirectory();
        BarLayout bar;
        using (var app = App(directory)) {
            var facts = new BarFacts(RowWidth: 446, ColumnRoom: 6);
            var shown = Bar(app, new AdoptBarLayout());
            Assert.Equal("| newTab share | find reader", Glass(app, shown));
            // One that nobody puts on any glass leaves the pairs as they are.
            Assert.Equal("| share find | newTab reader",
                Glass(app, app.Query(new EditBar(shown, new PutInColumn(BarPiece.NewTab, BarPiece.Reader), facts)).Layout));

            bar = Edited(app, shown, facts, new PutInColumn(BarPiece.Share, BarPiece.Reader, BarColumnGlass.Both));
            Assert.Equal("| newTab | find share reader", Glass(app, bar));
            bar = Edited(app, bar, facts, new PutInColumn(BarPiece.Reader, Before: null, BarColumnGlass.Own));
            Assert.Equal("| newTab | find share | reader", Glass(app, bar));
            // The rest of a piece of glass stays together when its first
            // button leaves.
            bar = Edited(app, bar, facts, new PutInColumn(BarPiece.Find, BarPiece.NewTab, BarColumnGlass.Below));
            Assert.Equal("| find newTab | share | reader", Glass(app, bar));
            // A new one goes beside the last while that stands alone.
            Assert.Equal("| find newTab | share | reader save",
                Glass(app, app.Query(new EditBar(bar, new PutInColumn(BarPiece.Save, Before: null), facts)).Layout));
        }
        using (var app = App(directory)) Assert.Equal(bar, Bar(app, new AdoptBarLayout()));
    }

    [Fact]
    public void AStoredBarComesBackWithWhatALaterBuildPutInIt() {
        using var directory = new StorageDirectory();
        BarLayout made;
        using (var app = App(directory)) {
            Assert.False(Bar(app, new AdoptBarLayout()).IsCustomized);
            made = Bar(app, new ApplyBarPreset(BarPreset.RightHand, ExpectedRevision: 0));
        }
        var stored = JsonNode.Parse(StoredBar(directory))!.AsObject();
        // A button this build does not know, after Back, and a value.
        stored["row"]!.AsArray().Insert(2, "later");
        stored["added"] = true;
        StoreBar(directory, stored.ToJsonString());
        using (var app = App(directory)) {
            var kept = Bar(app, new AdoptBarLayout());
            Assert.Equal(made, kept);
            Assert.Equal(BarPreset.RightHand, app.Query(new OfferBarPresets(Phone)).Presets.Single(offer => offer.IsCurrent).Preset);
            _ = Edited(app, kept, Phone, new TakeOutOfBar(BarPiece.NewTab));
        }
        stored = JsonNode.Parse(StoredBar(directory))!.AsObject();
        Assert.Equal(["address", "back", "later", "tabs"], stored["row"]!.AsArray().Select(name => (string)name!));
        Assert.True((bool)stored["added"]!);

        // One of a later shape shows as Crest's own and is never written over.
        const string Later = """{"schema":2,"revision":7,"edge":{"side":"left"}}""";
        StoreBar(directory, Later);
        using (var app = App(directory)) {
            var kept = Bar(app, new AdoptBarLayout());
            Assert.True(kept.IsReadOnly);
            Assert.Equal(CrestRow, kept.Row);
            Assert.Equal(7, kept.Revision);
            Assert.IsType<LayoutReadOnly>(Assert.Throws<Rejected>(() => app.Send(new ApplyBarPreset(BarPreset.RightHand, kept.Revision))).Rejection);
        }
        Assert.Equal(Later, StoredBar(directory));
    }

    [Fact]
    public void UndoAndRedoTakeTheBarBackWholeAndAnOlderRevisionIsRefused() {
        using var directory = new StorageDirectory();
        using var app = App(directory);
        var shown = Bar(app, new AdoptBarLayout());
        var top = Edited(app, shown, Phone, new MoveBar(BarEdge.Top));
        var taken = Edited(app, top, Phone, new TakeOutOfBar(BarPiece.Forward));
        Assert.Equal(new LayoutOutdated(taken.Revision),
            Assert.Throws<Rejected>(() => app.Send(new UndoBarChange(top.Revision))).Rejection);

        var undone = Bar(app, new UndoBarChange(taken.Revision));
        Assert.Equal(top with { Revision = undone.Revision }, undone);
        var redone = Bar(app, new RedoBarChange(undone.Revision));
        Assert.Equal(taken with { Revision = redone.Revision }, redone);

        var halfway = Bar(app, new UndoBarChange(redone.Revision));
        var first = app.Send(new UndoBarChange(halfway.Revision)).OfType<BarLayoutChanged>().Single();
        Assert.Equal(shown with { Revision = first.Layout.Revision }, first.Layout);
        Assert.Equal(new LayoutHistory(CanUndo: false, CanRedo: true, CanReset: false), first.History);
    }
}
