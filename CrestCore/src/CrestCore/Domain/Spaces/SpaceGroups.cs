using CrestCore.Contracts;

namespace CrestCore.Domain;

/// The groups `spaces` form, in order, where `pending` names the Spaces whose
/// deletion is under way.
/// <remarks>
/// Only Spaces that stay count. A Sub-Space whose deletion is under way belongs to no
/// group and is left as it is; a primary whose deletion is under way still leads the
/// Sub-Spaces that stay until it is removed, and leads nothing once none stays.
/// </remarks>
internal sealed class SpaceGroups(IReadOnlyList<SpaceState> spaces, IReadOnlySet<Guid> pending) {
    #region Variables

    /// The Sub-Spaces that stay, by the primary they name, in session order.
    private Dictionary<Guid, List<SpaceState>> Led => field ??= spaces.Where(space => space.PrimaryId is not null && Stays(space))
        .GroupBy(space => space.PrimaryId!.Value).ToDictionary(members => members.Key, members => members.ToList());

    /// The primaries that stay or still lead a Sub-Space that does.
    private IEnumerable<SpaceState> Primaries =>
        spaces.Where(space => space.PrimaryId is null && (Stays(space) || Led.ContainsKey(space.Id)));

    /// Every group, each where its primary sits.
    public IReadOnlyList<SpaceGroup> All =>
        [.. Primaries.Select(primary => new SpaceGroup(primary, Led.GetValueOrDefault(primary.Id) ?? []))];

    #endregion

    #region Actions - Rules

    /// The first rule the groups break, in session order, or null when they
    /// break none: every Sub-Space that stays names a primary the session
    /// holds, sits in its primary's group and browses with its profile, and no
    /// two groups browse with one profile.
    public SessionFlaw? Flaw() {
        var byId = ById();
        Guid? leading = null;
        var profiles = new HashSet<Guid>();
        foreach (var space in spaces) {
            if (space.PrimaryId is not { } primaryId) {
                if (!Stays(space) && !Led.ContainsKey(space.Id)) continue;
                leading = space.Id;
                if (!profiles.Add(space.ProfileId)) return SessionFlaw.SharedProfile;
                continue;
            }
            if (!Stays(space)) continue;
            if (!byId.TryGetValue(primaryId, out var primary) || primary.Id == space.Id || primary.PrimaryId is not null)
                return SessionFlaw.UnknownPrimary;
            if (leading != primaryId || space.ProfileId != primary.ProfileId) return SessionFlaw.ScatteredGroup;
        }
        return null;
    }

    private bool Stays(SpaceState space) => !pending.Contains(space.Id);

    private Dictionary<Guid, SpaceState> ById() => spaces.DistinctBy(space => space.Id).ToDictionary(space => space.Id);

    #endregion

    #region Actions - Repair

    /// The Spaces with every group mended; those whose deletion is under way
    /// stay exactly as they are. A Sub-Space whose primary is a Sub-Space
    /// itself joins that one's primary. The Sub-Spaces of a primary that is
    /// gone stay together, led by the first of them, which keeps their profile.
    /// A Sub-Space browses with its primary's profile. A group that took over a profile another group browses with
    /// gives it up and browses with its primary's own. Each group sits where
    /// its primary does, and its members' shared settings are settled; see
    /// `GroupSetting`. A Space that needs no mending is the same object.
    public IReadOnlyList<SpaceState> Regrouped() => Mended().Distinct().Aligned().Gathered().Settled();

    /// Every Sub-Space that stays names a primary the session holds, once:
    /// one whose primary is a Sub-Space joins that one's primary, and those
    /// whose primary is gone are led by the first of them.
    private SpaceGroups Mended() {
        var byId = ById();
        var result = spaces.ToList();
        var orphans = new Dictionary<Guid, List<int>>();
        for (var index = 0; index < result.Count; index++) {
            var space = result[index];
            if (!Stays(space) || space.PrimaryId is not { } primaryId) continue;
            if (PrimaryOf(byId, space, primaryId) is { } primary) {
                if (primary.Id != primaryId) result[index] = space with { Membership = space.Membership! with { PrimaryId = primary.Id } };
                continue;
            }
            if (!orphans.TryGetValue(primaryId, out var members)) orphans[primaryId] = members = [];
            members.Add(index);
        }
        foreach (var members in orphans.Values) {
            var modifiedAt = members.Max(index => result[index].Membership!.ModifiedAt);
            var leader = result[members[0]];
            result[members[0]] = leader with {
                Membership = leader.Membership!.SharedProfileId is { } profile
                    ? SpaceMembership.Leading(profile, modifiedAt) : SpaceMembership.Leaving(modifiedAt)
            };
            foreach (var index in members.Skip(1))
                result[index] = result[index] with { Membership = SpaceMembership.Joining(result[members[0]], modifiedAt) };
        }
        return new(result, pending);
    }

    /// The primary `space` joins when it names `primaryId`: that Space when it
    /// is a primary, its primary when it is a Sub-Space of one, or null when
    /// neither stays in the session.
    private static SpaceState? PrimaryOf(Dictionary<Guid, SpaceState> byId, SpaceState space, Guid primaryId) {
        if (!byId.TryGetValue(primaryId, out var named) || named.Id == space.Id) return null;
        if (named.PrimaryId is null) return named;
        return named.PrimaryId is { } next && next != space.Id && byId.TryGetValue(next, out var primary) && primary.PrimaryId is null
            ? primary : null;
    }

    /// No two groups browse with one profile: a primary that browses with its
    /// own profile keeps it, and of two primaries that took one over, the
    /// first keeps it while the other browses with its own again.
    private SpaceGroups Distinct() {
        var taken = Primaries.Where(primary => primary.Membership?.SharedProfileId is null).Select(primary => primary.ProfileId)
            .ToHashSet();
        var result = spaces.ToList();
        foreach (var primary in Primaries.Where(primary => primary.Membership?.SharedProfileId is not null)) {
            if (taken.Add(primary.ProfileId)) continue;
            var index = result.IndexOf(primary);
            result[index] = primary with { Membership = SpaceMembership.Leaving(primary.Membership!.ModifiedAt) };
        }
        return new(result, pending);
    }

    /// Every Sub-Space that stays browses with its primary's profile.
    private SpaceGroups Aligned() {
        var byId = ById();
        return new([.. spaces.Select(space => Stays(space) && space.PrimaryId is { } primaryId
            && byId[primaryId].ProfileId is var profile && space.ProfileId != profile
                ? space with { Membership = space.Membership! with { SharedProfileId = profile } } : space)], pending);
    }

    /// Each group's Sub-Spaces follow its primary, in their order, wherever
    /// they stood; every other Space keeps its place.
    private SpaceGroups Gathered() {
        var following = Led.Values.SelectMany(members => members).Select(member => member.Id).ToHashSet();
        var result = new List<SpaceState>(spaces.Count);
        foreach (var space in spaces) {
            if (following.Contains(space.Id)) continue;
            result.Add(space);
            if (Led.TryGetValue(space.Id, out var members)) result.AddRange(members);
        }
        return new(result, pending);
    }

    /// Every group's members that stay share its settings.
    private IReadOnlyList<SpaceState> Settled() {
        var settled = All.Where(group => group.SubSpaces.Count > 0).SelectMany(group => GroupSetting.Settled([.. group.Members.Where(Stays)]))
            .ToDictionary(member => member.Id);
        return [.. spaces.Select(space => settled.GetValueOrDefault(space.Id) ?? space)];
    }

    #endregion
}
