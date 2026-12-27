using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the card of the Space `SpaceId` would land on the board of every
/// Space, once it has been carried `Travel` cards toward the board's end from
/// where it was picked up, the board's scrolling included. `IsOut` is what the
/// last answer said, false as the carry begins. Nothing changes, so a platform
/// asks as the pointer moves or the board scrolls, and only measures,
/// recognizes the gesture and draws. A Space being deleted has no card, so
/// carrying it is refused and the order leaves it out.
public sealed record AimSpaceCard(Guid WorkspaceId, Guid SpaceId, double Travel, bool IsOut) : Query<SpaceCardAim> {
    #region Actions - Answering

    internal override SpaceCardAim Answer(CrestApp app) {
        var session = app.Device.Workspace(WorkspaceId).Current;
        if (session.PendingDeletion(session.KnownSpace(SpaceId).Id) is not null) throw new Rejected(new SpaceBeingDeleted(SpaceId));
        return new SpaceCardCarry(session, SpaceId).Aim(Travel, IsOut);
    }

    #endregion
}
