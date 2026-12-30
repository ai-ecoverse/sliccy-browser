using CrestCore.Application;

namespace CrestCore.Contracts;

/// A Space's tile in the Space switcher, which moves a carry to that Space.
public sealed record CarrySpaceZone(Guid SpaceId) : CarryZoneTarget {
    #region Variables

    internal override int Specificity => 3;

    internal override bool OutranksGap => true;

    #endregion

    #region Actions - Aiming

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) => targets.SpaceIds.Contains(SpaceId);

    internal override bool Accepts(CarryLift lift) => true;

    internal override CarryTarget? Aim(CarryAim aim, CarryZone zone) => new CarryOnSpace(SpaceId);

    internal override LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout) => frame;

    #endregion
}
