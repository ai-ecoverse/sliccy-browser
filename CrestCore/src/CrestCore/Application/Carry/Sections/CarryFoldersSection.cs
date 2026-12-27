namespace CrestCore.Contracts;

/// The folders of a Space at one level: inside the folder `ParentId`, or at
/// the Space's top, where folders stand among its saved tabs.
public sealed record CarryFoldersSection(Guid? ParentId) : CarrySection {
    #region Variables

    internal override TabPlacement? Tabs => null;

    internal override Guid? ParentFolderId => ParentId;

    #endregion

    #region Actions - Targets

    internal override ListDropTarget? List(DropTargetList targets, Guid spaceId) =>
        targets.Lists.FirstOrDefault(list => list.SpaceId == spaceId && list.FolderId == ParentId
            && (ParentId is not null || list.Section == TabPlacement.Saved));

    internal override bool IsOffered(DropTargetList targets, Guid spaceId) =>
        targets.Lists.Any(list => list.SpaceId == spaceId && list.FolderId == ParentId);

    internal override CarryShape? RestingShape(CarryArrangement arrangement) => null;

    #endregion
}
