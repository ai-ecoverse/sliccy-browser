namespace CrestCore.Contracts;

/// A landing after the last of the saved tabs and folders of the Space
/// `SpaceId`, through a place that stands for them.
public sealed record CarryOnSaved(Guid SpaceId) : CarryTarget {
    #region Actions - Landing

    /// The saved list at the top of the Space `spaceId` that `targets` offers,
    /// or null where they offer none.
    internal static ListDropTarget? List(DropTargetList targets, Guid spaceId) =>
        new CarryTabsSection(TabPlacement.Saved, null).List(targets, spaceId);

    internal override bool IsOffered(CarryLift lift) => List(lift.Targets, SpaceId) is not null;

    internal override Rejection? Refusal(CarryLift lift, Func<SidebarLandingPlace, Rejection?> check) =>
        List(lift.Targets, SpaceId) is { } list ? check(lift.Gap(list)) : null;

    internal override CarryShape? Shape(CarryShape? resting) => CarryShape.Row;

    internal override SidebarLandingPlace? Place(CarryLift lift) =>
        List(lift.Targets, SpaceId) is { } list ? lift.Gap(list) : null;

    #endregion
}
