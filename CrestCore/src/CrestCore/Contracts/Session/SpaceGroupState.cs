namespace CrestCore.Contracts;

#region Types

/// A Space of a group, and whether it may become a Sub-Space of another
/// group, which no Space of private browsing may.
public sealed record SpaceGroupMember(Guid SpaceId, bool MayJoinAnother);

#endregion

/// A group of Spaces that share one session, as `SpaceGroup` forms it: the
/// primary, then the Sub-Spaces that stay, in order. A Space on its own is a
/// group of one. A Sub-Space being deleted belongs to no group, and a primary
/// being deleted leads its group until it is removed or no Sub-Space stays.
public sealed record SpaceGroupState(Guid PrimaryId, IReadOnlyList<SpaceGroupMember> Members) {
    #region Variables

    /// Collections are owned when constructed or replaced on a copy.
    public IReadOnlyList<SpaceGroupMember> Members {
        get;
        init => field = [.. value];
    } = [.. Members];

    #endregion

    #region Actions - Equality

    public bool Equals(SpaceGroupState? other) => ReferenceEquals(this, other) || other is not null
        && PrimaryId == other.PrimaryId
        && Members.SequenceEqual(other.Members);

    public override int GetHashCode() => HashCode.Combine(PrimaryId, Members.Count);

    #endregion
}
