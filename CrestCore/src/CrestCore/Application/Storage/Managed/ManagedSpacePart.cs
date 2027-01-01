using CrestCore.Contracts;

namespace CrestCore.Application;

/// The managed account's Space with everything else a session says of it: its
/// place among the Spaces, whether a launch opens it, and its deletion once
/// one began. `ManagedSpaceStore` keeps it, and the library the rest.
internal sealed record ManagedSpacePart(SpaceState Space, int Place, bool OpensLaunches, SpaceDeletionState? Deletion) {
    #region Variables

    /// A session of the Space alone, as its own library holds it. A deletion is never in there.
    public SessionState Alone => new([Space], OpensLaunches ? Space.Id : null, DisposableSeedMarker: null, SpaceDeletions: [], AppPreferences: null);

    #endregion

    #region Actions - Rules

    /// The managed Space of `session` when it stays and isn't one of
    /// `leaving`, counted so that it never stands in for the last Space of the
    /// person's own.
    public static int StayingBeside(SessionState session, params IReadOnlyCollection<Guid> leaving) =>
        Of(session) is { Deletion: null } part && !leaving.Contains(part.Space.Id) ? 1 : 0;

    /// The rule `next`, an edit of `basis`, breaks by what it does with the
    /// managed Space, or null: there is one at most, it stays managed as it
    /// was made, it joins no group, shares no profile and saves no passwords,
    /// which would sync, and no tab or folder moves into it or out of it.
    public static Rejection? Flaw(SessionState basis, SessionState next) {
        var (before, after) = (Of(basis)?.Space, Of(next)?.Space);
        if (before is null && after is null) return null;
        if (after is null) return next.Space(before!.Id) is null ? null : new ManagedSpaceKeepsApart(before.Id);
        // An edit answers only for what it changes: one that leaves a flaw it found refuses nothing.
        if (basis.Space(after.Id) is { IsManaged: false } || !KeepsApart(next, after) && (before is null || KeepsApart(basis, before)))
            return new ManagedSpaceKeepsApart(after.Id);
        HashSet<Guid> held = before is null ? [] : Items(before), holds = before is not null && SameItems(before, after) ? held : Items(after);
        if (ReferenceEquals(held, holds)) return null;
        bool cameIn = basis.Spaces.Any(space => space.Id != after.Id && Items(space).Overlaps(holds));
        bool wentOut = next.Spaces.Any(space => space.Id != after.Id && Items(space).Overlaps(held));
        return cameIn || wentOut ? new ManagedSpaceKeepsApart(after.Id) : null;
    }

    /// Whether `space`, the managed Space of `session`, is its only one, alone
    /// in its group and its profile, and saves no passwords.
    private static bool KeepsApart(SessionState session, SpaceState space) => space.Membership is null && !space.Settings.CredentialPreferences.IsEnabled
        && session.Spaces.All(other => other.Id == space.Id || !other.IsManaged && other.PrimaryId != space.Id && other.ProfileId != space.ProfileId);

    private static bool SameItems(SpaceState space, SpaceState other) => ReferenceEquals(space.Tabs, other.Tabs)
        && ReferenceEquals(space.Folders, other.Folders) && ReferenceEquals(space.ArchivedTabs, other.ArchivedTabs);

    /// The identities of what a Space could hand to another.
    private static HashSet<Guid> Items(SpaceState space) => [.. space.Tabs.Select(tab => tab.Id), .. space.Folders.Select(folder => folder.Id),
        .. space.ArchivedTabs.Select(archived => archived.Tab.Id)];

    #endregion

    #region Actions - Sessions

    /// The part of `session` its managed Space is, or null when it has none.
    public static ManagedSpacePart? Of(SessionState session) {
        for (int place = 0; place < session.Spaces.Count; place++)
            if (session.Spaces[place] is { IsManaged: true } space)
                return new(space, place, session.DefaultSpaceId == space.Id, session.PendingDeletion(space.Id));
        return null;
    }

    /// `session` without its managed Space and without anything that names it.
    /// A session that has none is itself.
    public static SessionState Rest(SessionState session) => Of(session) is not { } part ? session : session with {
        Spaces = [.. session.Spaces.Where(space => space.Id != part.Space.Id)],
        DefaultSpaceId = part.OpensLaunches ? null : session.DefaultSpaceId,
        SpaceDeletions = [.. session.SpaceDeletions.Where(deletion => deletion.SpaceId != part.Space.Id)]
    };

    /// `session` with this Space back in its place.
    public SessionState JoinedTo(SessionState session) => session with {
        Spaces = [.. session.Spaces.Take(Place), Space, .. session.Spaces.Skip(Place)],
        DefaultSpaceId = OpensLaunches ? Space.Id : session.DefaultSpaceId,
        SpaceDeletions = Deletion is null ? session.SpaceDeletions : [.. session.SpaceDeletions, Deletion]
    };

    #endregion
}
