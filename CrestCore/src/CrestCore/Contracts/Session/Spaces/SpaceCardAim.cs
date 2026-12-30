namespace CrestCore.Contracts;

#region Types

/// A place the cards carried along the board may take, by where the first of
/// them would stand in the order, and what letting go there asks first: to
/// join the group whose first Space `Joins` names, or to separate the carried
/// Sub-Space from its own. Neither only puts the Spaces in a new order.
public sealed record SpaceCardPlace(int Index, Guid? Joins, bool Separates);

#endregion

/// Where a Space's card carried along the board of every Space stands and
/// would land.
///
/// `Carried` are the Spaces whose cards go together, in order: a whole group
/// for its primary's card, or the one Space. `Order` is the order the board
/// lays every Space it shows out in now, the carried ones where they would
/// land, which is one of `Places`. `ShownTravel` is how far the carried cards
/// stand from where they were picked up, in cards toward the board's end, held
/// back while a Sub-Space is pulled past its group, and `Strain` how far it is
/// pulled, from 0 to 1, where it comes out. `IsOut` says it came out, which
/// the next question sends back.
///
/// Letting go now joins the group whose first Space `Joins` names, separates
/// the carried Sub-Space from its group, or only reorders, each once
/// `Moves`: a card let go where it was picked up changes nothing.
public sealed record SpaceCardAim(IReadOnlyList<Guid> Carried, IReadOnlyList<Guid> Order, IReadOnlyList<SpaceCardPlace> Places,
    double ShownTravel, double Strain, bool IsOut, Guid? Joins, bool Separates, bool Moves);
