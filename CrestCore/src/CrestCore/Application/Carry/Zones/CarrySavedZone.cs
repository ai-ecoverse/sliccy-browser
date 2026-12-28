using CrestCore.Application;

namespace CrestCore.Contracts;

/// A place that saves what a carry lets go of there, for a sidebar that does
/// not show its saved tabs where the carry can reach them.
public sealed record CarrySavedZone : CarryZoneTarget {
    #region Variables

    internal override int Specificity => 3;

    internal override bool OutranksGap => true;

    #endregion

    #region Actions - Aiming

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) => CarryOnSaved.List(targets, spaceId) is not null;

    internal override bool Accepts(CarryLift lift) => true;

    internal override CarryTarget? Aim(CarryAim aim, CarryZone zone) => new CarryOnSaved(aim.SpaceId);

    internal override LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout) => frame;

    #endregion
}
