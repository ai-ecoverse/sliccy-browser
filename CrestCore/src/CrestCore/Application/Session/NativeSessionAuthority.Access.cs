using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

public sealed partial class NativeSessionAuthority {
    #region Variables

    private SpaceAccessAuthority? access;

    /// Sync materialization consults the same grants the command gate uses, so
    /// an incoming record cannot remove protection this device never unlocked.
    internal SpaceAccessAuthority? Access { get { lock (Gate) return access; } }

    /// The Spaces this process may not show, as the device last published them.
    private IReadOnlySet<Guid> publishedLocks = new HashSet<Guid>();

    #endregion

    #region Actions - Access

    /// Locking is process-local, so the grants and the session records that name
    /// the policy have to meet in the same process: the device attaches its
    /// grants to every session it shows. A borrowed workspace inherits its
    /// source's authority; nothing else can substitute one.
    internal void AttachAccess(SpaceAccessAuthority authority) {
        ArgumentNullException.ThrowIfNull(authority);
        lock (Gate) {
            if (access is not null && !ReferenceEquals(access, authority))
                throw new InvalidOperationException("A session consults one set of grants.");
            access = authority;
        }
    }

    /// The Space profile a request to unlock `spaceId` names, and whether its
    /// policy asks for authentication. Throws `Rejected` with `UnknownSpace`
    /// for a Space the session does not hold, and `SpaceBeingDeleted` for one
    /// that is going away. One unlock opens the Space's whole group, which a
    /// borrowed session reads from its owner.
    internal (IReadOnlyList<SpaceAccessAssignment> Assignments, bool RequiresAuthentication) Unlockable(Guid spaceId) {
        lock (Gate) {
            var space = session.KnownSpace(spaceId);
            if (session.PendingDeletion(spaceId) is not null || borrowedSource?.IsDeleting(spaceId) == true)
                throw new Rejected(new SpaceBeingDeleted(spaceId));
            var grouped = borrowedSource?.session ?? session;
            SpaceState[] members = [.. grouped.GroupOf(spaceId)?.Members.Where(member => grouped.PendingDeletion(member.Id) is null) ?? [space]];
            return ([.. members.Select(member => new SpaceAccessAssignment(member.Id, member.OwnProfileId))],
                members.Any(member => member.Settings.RequiresAuthentication));
        }
    }

    /// The workspace as a reader opens it now: the whole session, each Space
    /// saying whether this process may show it.
    internal WorkspaceOpened Opened() {
        RequireDeviceLockNotHeldHere();
        lock (Gate) return new(workspaceId, Kind, session with { LockedSpaceIds = LockedSpaces(session) });
    }

    /// The changes from `previous` to `next`, two states of this session, and
    /// to which of its Spaces this process may show since the device last
    /// published them. The two states are the same once only the grants changed.
    internal IReadOnlyList<Change> Changes(SessionState previous, SessionState next) {
        RequireDeviceLockNotHeldHere();
        IReadOnlySet<Guid> before, after;
        lock (Gate) (before, after) = (publishedLocks, publishedLocks = LockedSpaces(next));
        return SessionChanges.Publish(workspaceId, previous with { LockedSpaceIds = before }, next with { LockedSpaceIds = after });
    }

    /// The Spaces of `value`, a state of this session, that this process may
    /// not show. The caller holds the gate.
    private HashSet<Guid> LockedSpaces(SessionState value) =>
        [.. value.Spaces.Where(space => IsLockedUnderGate(value, space)).Select(space => space.Id)];

    /// Whether this process holds no grant to show `space`.
    internal bool IsLocked(SpaceState space) {
        RequireDeviceLockNotHeldHere();
        lock (Gate) return IsLockedUnderGate(space);
    }

    private bool IsLockedUnderGate(SpaceState space) => IsLockedUnderGate(session, space);

    /// A Space of `value`, a state of this session, is locked while this
    /// process holds no grant for it, or for another Space that stays and
    /// browses with its profile: the gate guards the session, which a group
    /// shares.
    private bool IsLockedUnderGate(SessionState value, SpaceState space) {
        if (access is null) return false;
        lock (access)
            return Locked(space) || value.Spaces.Any(other => other.Id != space.Id && other.ProfileId == space.ProfileId
                && value.PendingDeletion(other.Id) is null && Locked(other));
    }

    /// Whether this process holds no grant for `space` itself. The caller
    /// holds the grants' lock.
    private bool Locked(SpaceState space) =>
        access!.IsLocked(new SpaceAccessAssignment(space.Id, space.OwnProfileId), space.Settings.RequiresAuthentication);

    #endregion
}
