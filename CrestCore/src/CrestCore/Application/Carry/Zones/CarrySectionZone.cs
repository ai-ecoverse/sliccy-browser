using CrestCore.Application;

namespace CrestCore.Contracts;

/// A list a carry lands among the rows of.
public sealed record CarrySectionZone(CarrySection List) : CarryZoneTarget {
    #region Static Variables

    /// The most a list inside a folder draws its aim in from its ends along
    /// its line, leaving the folder's own edges to the folder around it.
    private const double FolderListInset = 8;

    #endregion

    #region Variables

    internal override CarrySection? Section => List;

    internal override int Specificity => 1;

    internal override int NestingDepth => List.ParentFolderId is null ? 0 : 1;

    #endregion

    #region Actions - Aiming

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) => List.IsOffered(targets, spaceId);

    internal override bool Accepts(CarryLift lift) => lift.Accepts(List);

    internal override CarryTarget? Aim(CarryAim aim, CarryZone zone) => aim.CardTarget(List, zone) ?? aim.InsertionTarget(List, zone);

    internal override LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout) {
        if (!zone.Arrangement.GivesWay) return frame;
        if (List.ParentFolderId is { } parent && layout.Hides(new CarryRowId(SidebarRowKind.Folder, parent))) return null;
        return layout.Projected(frame, zone.Holder, zone.Arrangement, layout.HoldsGap(List, frame, zone.Holder));
    }

    internal override LayoutFrame AimingFrame(LayoutFrame frame, CarryArrangement arrangement) {
        if (List.ParentFolderId is null) return frame;
        var axis = arrangement.Axis;
        return axis.Inset(frame, Math.Min(FolderListInset, axis.Length(frame) / 4));
    }

    #endregion
}
