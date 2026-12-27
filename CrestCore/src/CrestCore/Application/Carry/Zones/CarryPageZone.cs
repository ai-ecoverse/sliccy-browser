using CrestCore.Application;

namespace CrestCore.Contracts;

/// The page of the Space `SpaceId`, whose cards a carry joins as a split.
public sealed record CarryPageZone(Guid SpaceId) : CarryZoneTarget {
    #region Variables

    internal override int Specificity => 0;

    internal override bool IsPage => true;

    #endregion

    #region Actions - Aiming

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) => targets.Split is { Refusal: null };

    internal override bool Accepts(CarryLift lift) => lift.JoinsCards(SpaceId);

    internal override CarryTarget? Aim(CarryAim aim, CarryZone zone) => aim.SplitInsertTarget(SpaceId);

    internal override LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout) => frame;

    #endregion
}
