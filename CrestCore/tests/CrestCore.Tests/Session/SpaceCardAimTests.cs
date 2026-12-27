using System.Text.Json.Nodes;

using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;

namespace CrestCore.Tests;

/// Where a Space's card carried along the board of every Space lands: which
/// places keep it in its group, separate it, or have it join another, which
/// decides whose session a Space shares. The board holds "Work" with three
/// Sub-Spaces, a Space on its own, and "Home" with one.
public sealed class SpaceCardAimTests : IDisposable {
    #region Static Variables

    private static readonly Guid Work = Fixed(3_500), First = Fixed(3_501), Second = Fixed(3_502), Third = Fixed(3_503),
        Alone = Fixed(3_510), Home = Fixed(3_520), Guest = Fixed(3_521);

    #endregion

    #region Variables

    private readonly TestDevice device = new(SessionOf(
        SpaceOf(Work, Fixed(3_590)), Under(Work, Fixed(3_590), First), Under(Work, Fixed(3_590), Second), Under(Work, Fixed(3_590), Third),
        SpaceOf(Alone, Fixed(3_591)), SpaceOf(Home, Fixed(3_592)), Under(Home, Fixed(3_592), Guest)));

    #endregion

    #region Actions - Fixture

    private static JsonObject Under(Guid primary, Guid profile, Guid space) =>
        Joined(SpaceOf(space, Guid.NewGuid()), primary, profile, at: 100);

    /// The answer once the card of `space` was carried through each of
    /// `travel` in turn.
    private SpaceCardAim Carried(Guid space, params double[] travel) {
        var aim = device.Query(new AimSpaceCard(device.Workspace, space, Travel: 0, IsOut: false));
        Assert.False(aim.Moves);
        foreach (double step in travel) aim = device.Query(new AimSpaceCard(device.Workspace, space, step, aim.IsOut));
        return aim;
    }

    public void Dispose() => device.Dispose();

    #endregion

    #region Actions - Within a group

    /// A Sub-Space moves among its group's Sub-Spaces, and pulled a little past
    /// either end it is held back at that end: never ahead of its primary.
    [Fact]
    public void ASubSpaceMovesWithinItsGroupAndIsHeldAtItsEnds() {
        var middle = Carried(Third, -1);
        Assert.Equal([Work, First, Third, Second, Alone, Home, Guest], middle.Order);
        Assert.Equal((-1, 0, false, null, false, true),
            (middle.ShownTravel, middle.Strain, middle.IsOut, middle.Joins, middle.Separates, middle.Moves));

        var ahead = Carried(Second, -1.5);
        Assert.Equal([Work, Second, First, Third, Alone, Home, Guest], ahead.Order);
        Assert.Equal((-1.125, 0.5 / 0.6, false, false), (ahead.ShownTravel, ahead.Strain, ahead.IsOut, ahead.Separates));

        var past = Carried(Third, 0.5);
        Assert.Equal((0.125, 0.5 / 0.6, false, false, false), (past.ShownTravel, past.Strain, past.IsOut, past.Separates, past.Moves));
    }

    #endregion

    #region Actions - Leaving and joining

    /// Pulled far enough a Sub-Space comes out and stays out: it separates
    /// between the groups, joins the group it stands inside, and only moves
    /// once back among its own.
    [Fact]
    public void ASubSpacePulledOutSeparatesJoinsAnotherGroupOrReturns() {
        var left = Carried(Third, 0.75);
        Assert.Equal([Work, First, Second, Alone, Third, Home, Guest], left.Order);
        Assert.Equal((0.75, 0, true, null, true), (left.ShownTravel, left.Strain, left.IsOut, left.Joins, left.Separates));

        var ahead = Carried(First, -0.75);
        Assert.Equal((First, true), (ahead.Order[0], ahead.Separates));

        var joining = Carried(Third, 0.75, 2);
        Assert.Equal([Work, First, Second, Alone, Home, Third, Guest], joining.Order);
        Assert.Equal((Home, false, true), (joining.Joins, joining.Separates, joining.Moves));

        var back = Carried(Third, 2, -0.9);
        Assert.Equal([Work, First, Third, Second, Alone, Home, Guest], back.Order);
        Assert.Equal((true, null, false), (back.IsOut, back.Joins, back.Separates));
    }

    /// A Space on its own joins a group only between its cards, always after
    /// its primary, and only moves anywhere else.
    [Fact]
    public void ASpaceOnItsOwnJoinsTheGroupItIsLetGoInside() {
        var inside = Carried(Alone, -3);
        Assert.Equal([Work, Alone, First, Second, Third, Home, Guest], inside.Order);
        Assert.Equal((Work, false), (inside.Joins, inside.Separates));

        var ahead = Carried(Alone, -4);
        Assert.Equal((Alone, null, false), (ahead.Order[0], ahead.Joins, ahead.Separates));
        Assert.Null(Carried(Alone, 2).Joins);
    }

    /// A primary carries its whole group past the other groups, never into
    /// one, so it never becomes a Sub-Space.
    [Fact]
    public void APrimaryCarriesItsGroupPastTheOthersAndNeverJoins() {
        var carried = Carried(Work, 1.9);

        Assert.Equal([Work, First, Second, Third], carried.Carried);
        Assert.Equal([Alone, Work, First, Second, Third, Home, Guest], carried.Order);
        Assert.Equal([0, 1, 3], carried.Places.Select(place => place.Index));
        Assert.Equal((false, null, false), (carried.IsOut, carried.Joins, carried.Separates));
    }

    #endregion

    #region Actions - Refusing

    /// A Space being deleted has no card to carry or to stand among.
    [Fact]
    public void ASpaceBeingDeletedHasNoCard() {
        device.Send(new BeginDeletingSpace(device.Workspace, device.Open(Work), Alone, Guid.NewGuid()));

        Assert.Equal([Work, First, Second, Home, Third, Guest], Carried(Third, 1.2).Order);
        Assert.IsType<SpaceBeingDeleted>(Assert.Throws<Rejected>(() => Carried(Alone)).Rejection);
    }

    #endregion
}
