using CrestCore.Application;

namespace CrestCore.Contracts;

/// A landing among the rows of `Section` in the Space `SpaceId`, before the
/// row `Before`, or at the end when it is null, which is the `Index`th place
/// among the rows that stay. `Holder` drew the list, as `Arrangement` orders
/// it.
public sealed record CarryInsert(CarrySection Section, CarryRowId? Before, int Index, Guid SpaceId, Guid? Holder,
    CarryArrangement Arrangement) : CarryTarget {
    #region Variables

    internal override CarryInsert? Insertion => this;

    #endregion

    #region Actions - Landing

    internal override bool IsOffered(CarryLift lift) => Section.List(lift.Targets, SpaceId) is not null;

    internal override Rejection? Refusal(CarryLift lift, Func<SidebarLandingPlace, Rejection?> check) =>
        Section.List(lift.Targets, SpaceId) is { } list ? check(lift.Gap(list)) : null;

    internal override CarryShape? Shape(CarryShape? resting) => Section.RestingShape(Arrangement);

    internal override SidebarLandingPlace? Place(CarryLift lift) =>
        Section.List(lift.Targets, SpaceId) is { } list ? lift.Gap(list, Before) : null;

    #endregion

    #region Actions - Settling

    /// In the room the list opens for it.
    internal override LayoutFrame? Landing(CarryPass pass) => pass.Room(this);

    #endregion
}
