namespace CrestCore.Contracts;

/// A landing in the Space `SpaceId`, through its tile in the Space switcher.
public sealed record CarryOnSpace(Guid SpaceId) : CarryTarget {
    #region Actions - Landing

    internal override bool IsOffered(CarryLift lift) => lift.Targets.SpaceIds.Contains(SpaceId);

    internal override Rejection? Refusal(CarryLift lift, Func<SidebarLandingPlace, Rejection?> check) =>
        check(new SidebarSpaceTile(SpaceId));

    internal override CarryShape? Shape(CarryShape? resting) => resting;

    internal override SidebarLandingPlace? Place(CarryLift lift) => new SidebarSpaceTile(SpaceId);

    #endregion
}
