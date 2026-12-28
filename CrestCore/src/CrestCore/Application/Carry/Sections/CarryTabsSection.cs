namespace CrestCore.Contracts;

/// The tabs of `Placement` in a Space, loose at its top or in the folder
/// `FolderId`.
public sealed record CarryTabsSection(TabPlacement Placement, Guid? FolderId) : CarrySection {
    #region Variables

    internal override TabPlacement? Tabs => Placement;

    internal override Guid? ParentFolderId => FolderId;

    #endregion

    #region Actions - Targets

    internal override ListDropTarget? List(DropTargetList targets, Guid spaceId) =>
        targets.Lists.FirstOrDefault(list => list.SpaceId == spaceId && list.Section == Placement && list.FolderId == FolderId);

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) => List(targets, spaceId) is not null;

    internal override CarryShape? RestingShape(CarryArrangement arrangement) => arrangement.RestingShape;

    #endregion
}
