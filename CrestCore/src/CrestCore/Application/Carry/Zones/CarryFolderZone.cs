using CrestCore.Application;

namespace CrestCore.Contracts;

/// A folder's own row, which takes a carry into the folder through its
/// middle, leaving its edges to the list around it.
public sealed record CarryFolderZone(Guid FolderId) : CarryZoneTarget {
    #region Variables

    internal override int Specificity => 2;

    internal override bool Nests => true;

    #endregion

    #region Actions - Aiming

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) =>
        targets.Lists.Any(list => list.SpaceId == spaceId && list.FolderId == FolderId);

    internal override bool Accepts(CarryLift lift) => true;

    /// Into the folder, unless the carry is the folder itself.
    internal override CarryTarget? Aim(CarryAim aim, CarryZone zone) =>
        aim.Lift.Item.Row == new CarryRowId(SidebarRowKind.Folder, FolderId) ? null : new CarryIntoFolder(FolderId, aim.SpaceId);

    internal override LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout) =>
        layout.Hides(new CarryRowId(SidebarRowKind.Folder, FolderId)) ? null
            : layout.Projected(frame, zone.Holder, zone.Arrangement, containsGap: false);

    internal override LayoutFrame AimingFrame(LayoutFrame frame, CarryArrangement arrangement) =>
        CarryAim.NestingFrame(frame, arrangement);

    #endregion
}
