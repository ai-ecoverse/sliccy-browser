namespace CrestCore.Contracts;

/// A landing into the folder `FolderId` of the Space `SpaceId`.
public sealed record CarryIntoFolder(Guid FolderId, Guid SpaceId) : CarryTarget {
    #region Variables

    internal override CarryRowId? LandingRow => new CarryRowId(SidebarRowKind.Folder, FolderId);

    internal override Guid? TargetedFolderId => FolderId;

    #endregion

    #region Actions - Landing

    internal override bool IsOffered(CarryLift lift) => List(lift) is not null;

    internal override Rejection? Refusal(CarryLift lift, Func<SidebarLandingPlace, Rejection?> check) =>
        List(lift) is { } list ? check(lift.Gap(list)) : null;

    internal override CarryShape? Shape(CarryShape? resting) => CarryShape.Row;

    internal override SidebarLandingPlace? Place(CarryLift lift) => List(lift) is { } list ? lift.Gap(list) : null;

    /// The folder's list among the lift's drop targets.
    private ListDropTarget? List(CarryLift lift) =>
        lift.Targets.Lists.FirstOrDefault(list => list.SpaceId == SpaceId && list.FolderId == FolderId);

    #endregion
}
