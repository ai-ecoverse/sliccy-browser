using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests.Session;

/// Editing a fill's colors keeps what a person picked: a linked drag never bends the gradient, a color
/// they moved stays where they put it, and a fill never holds more or fewer colors than it may.
public sealed class FillDraftTests {
    #region Static Variables

    private static readonly BrandColor Indigo = new(0.29, 0.27, 0.72), Sky = new(0.36, 0.68, 0.90), Sand = new(0.88, 0.78, 0.58);

    private static readonly StandaloneAnswers Answers = new();

    #endregion

    #region Actions - Tests

    /// A drag that takes the other colors to black, white and the rim brings each back to its place, since
    /// every linked move turns from where the drag began.
    [Fact]
    public void ALinkedDragTurnsFromWhereItBegan() {
        var opened = Answers.Query(new OpenedFillDraft(new([Indigo, Sky, Sand], SpaceGradientKind.Radial, 45)));
        Assert.Equal(SpaceGradientKind.Linear, opened.Fill.Kind);
        int key = opened.Stops[1].Key;
        var draft = opened;
        foreach (var color in (BrandColor[])[new(0, 0, 0), new(1, 1, 1), new(1, 0, 0), new(0.5, 0.5, 0.5), Sky])
            draft = Edited(draft, new MoveFillColor(key, color, Linked: true));
        Assert.All(opened.Fill.Colors.Zip(draft.Fill.Colors), pair => Assert.True(pair.First.Matches(pair.Second)));

        draft = Edited(draft, new MoveFillColor(key, Sand, Linked: false));
        Assert.Null(draft.Shape);
        Assert.Equal(Sand, draft.Fill.Colors[1]);
        Assert.True(draft.Fill.Colors[0].Matches(Indigo));
    }

    /// Crest puts back a second color it placed when a third is added, and leaves one the person moved.
    [Fact]
    public void AThirdColorMovesOnlyASecondThatIsStillCrests() {
        var two = Edited(Answers.Query(new OpenedFillDraft(ColorFill.Of(Indigo))), new AddFillColor());
        int second = two.Stops[1].Key;
        Assert.True(two.Stops[1].PlacedByCrest);
        var repainted = Edited(two, new MoveFillColor(two.Stops[0].Key, Sand, Linked: false));
        Assert.NotEqual(two.Fill.Colors[1], Edited(repainted, new AddFillColor()).Fill.Colors[1]);

        var moved = Edited(two, new MoveFillColor(second, Sky, Linked: true));
        Assert.False(moved.Stops[1].PlacedByCrest);
        Assert.Equal(Sky, Edited(moved, new AddFillColor()).Fill.Colors[1]);
    }

    /// The most colors take no other and the last one stays, and no color takes a key another had.
    [Fact]
    public void AFillKeepsItsMostAndFewestColors() {
        var draft = Answers.Query(new OpenedFillDraft(new([Indigo, Sky, Sand], SpaceGradientKind.Linear, 90)));
        Assert.Equal(draft, Edited(draft, new AddFillColor()));
        int last = draft.Stops[^1].Key;
        var readded = Edited(Edited(draft, new RemoveFillColor(last)), new AddFillColor());
        Assert.Equal(ColorFill.MaximumColors, readded.Fill.Colors.Count);
        Assert.DoesNotContain(last, readded.Stops.Select(stop => stop.Key));

        var followed = Edited(readded, new FollowFill(ColorFill.Of(Sand)));
        int only = Assert.Single(followed.Stops).Key;
        Assert.DoesNotContain(only, readded.Stops.Select(stop => stop.Key));
        Assert.Equal(followed, Edited(followed, new RemoveFillColor(only)));
    }

    #endregion

    #region Actions - Editing

    private static FillDraft Edited(FillDraft draft, FillEdit edit) => Answers.Query(new EditedFillDraft(draft, edit));

    #endregion
}
