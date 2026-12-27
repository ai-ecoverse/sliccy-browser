using CrestCore.Contracts;

namespace CrestCore.Application;

/// A Space's card carried along the board of every Space, whose cards stand
/// one place apart in the Spaces' order. A group's primary carries its whole
/// group. A Sub-Space stays among its group's Sub-Spaces, held back as it is
/// pulled past them, until pulled far enough to come out, and separates once
/// let go outside its group. A Space on its own, or a Sub-Space that came out,
/// joins the group it is let go inside, always after that group's first Space.
internal sealed class SpaceCardCarry {
    #region Static Variables

    /// How far past its group's last place, in places, a Sub-Space is pulled
    /// before it comes out of the group.
    private const double GroupBreakaway = 0.6;

    /// How much of the pull past its group a Sub-Space follows until then.
    private const double GroupGive = 0.25;

    #endregion

    #region Variables

    /// The Spaces carried together, in order.
    private readonly IReadOnlyList<Guid> carried;

    /// The Spaces that stay where they are, in order.
    private readonly IReadOnlyList<Guid> others;

    /// Where the first carried card was picked up in the order.
    private readonly int start;

    /// Every place the carried cards may take, in order, once nothing holds
    /// them.
    private readonly IReadOnlyList<SpaceCardPlace> places;

    /// The places among its own group's Sub-Spaces, which hold a carried
    /// Sub-Space until it comes out; empty for any other card.
    private readonly IReadOnlyList<SpaceCardPlace> held;

    #endregion

    #region Constructors

    /// The card of the Space `spaceId` names, one of `session` that stays.
    internal SpaceCardCarry(SessionState session, Guid spaceId) {
        var deleting = session.DeletingSpaceIds;
        List<List<SpaceGroupMember>> groups = [.. session.SpaceGroups
            .Select(group => group.Members.Where(member => !deleting.Contains(member.SpaceId)).ToList()).Where(group => group.Count > 0)];
        var own = groups.First(group => group.Any(member => member.SpaceId == spaceId));
        bool isSubSpace = own[0].SpaceId != spaceId;
        List<SpaceGroupMember> lifted = isSubSpace ? [own.First(member => member.SpaceId == spaceId)] : own;
        bool joinsGroups = lifted is [{ MayJoinAnother: true }];

        carried = [.. lifted.Select(member => member.SpaceId)];
        start = groups.SelectMany(group => group).TakeWhile(member => member != lifted[0]).Count();
        others = [.. groups.SelectMany(group => group).Except(lifted).Select(member => member.SpaceId)];

        // One place before the first group, then one after each card that stays. After a card of its own group a Sub-Space
        // only moves, inside another group a Space joins it, and between the groups a Sub-Space has left its own.
        List<SpaceCardPlace> open = [new(0, Joins: null, Separates: isSubSpace)], among = [];
        int index = 0;
        foreach (var group in groups) {
            List<SpaceGroupMember> staying = [.. group.Except(lifted)];
            foreach (var member in staying) {
                index++;
                if (group == own) among.Add(new(index, Joins: null, Separates: false));
                else if (member == staying[^1]) open.Add(new(index, Joins: null, Separates: isSubSpace));
                else if (joinsGroups) open.Add(new(index, Joins: staying[0].SpaceId, Separates: false));
            }
        }
        held = among;
        places = [.. open.Concat(among).OrderBy(place => place.Index)];
    }

    #endregion

    #region Actions - Aiming

    /// Where the card stands and would land once carried `travel` places
    /// toward the end of the order, by a Sub-Space that already came out of
    /// its group when `isOut`.
    internal SpaceCardAim Aim(double travel, bool isOut) {
        double wanted = start + travel, shown = wanted, strain = 0;
        bool holds = false;
        if (held.Count > 0 && !isOut) {
            double nearest = Math.Clamp(wanted, held[0].Index, held[^1].Index), past = Math.Abs(wanted - nearest);
            holds = past <= GroupBreakaway;
            if (holds) (shown, strain) = (nearest + (wanted - nearest) * GroupGive, past / GroupBreakaway);
        }
        var open = holds ? held : places;
        var landing = open.MinBy(place => Math.Abs(place.Index - shown))!;
        return new(carried, [.. others.Take(landing.Index), .. carried, .. others.Skip(landing.Index)], open, shown - start, strain,
            IsOut: held.Count > 0 && !holds, landing.Joins, landing.Separates, Moves: landing.Index != start);
    }

    #endregion
}
