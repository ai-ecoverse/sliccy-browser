using CrestCore.Application;

namespace CrestCore.Contracts;

/// The middle of a tab's row, or of a split's, which folds a carry around
/// the tab or adds it to the split, reached as `Reach` says: where the row
/// is drawn, where it rests before the rows step aside, or over the row and
/// the cluster its parts float out in. The core finds these from the rows a
/// platform measured, so no platform registers one.
internal sealed record CarryTabRowZone(CarryTabDrop Drop, CarryTabReach Reach) : CarryZoneTarget {
    #region Variables

    internal override int Specificity => Reach.Specificity;

    internal override bool Nests => true;

    internal override bool OutranksGap => Reach.OutranksGap;

    #endregion

    #region Actions - Aiming

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) => Drop.Parts(targets).Count > 0;

    internal override bool Accepts(CarryLift lift) => lift.FoldsAround(Drop.TabId);

    internal override CarryTarget? Aim(CarryAim aim, CarryZone zone) => aim.TabDropTarget(Drop, Reach);

    internal override LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout) =>
        layout.Hides(Drop.Row) ? null : layout.Projected(frame, zone.Holder, zone.Arrangement, containsGap: false);

    #endregion
}
