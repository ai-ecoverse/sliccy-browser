namespace CrestCore.Contracts;

/// A landing among the cards the page shows for the Space `SpaceId`, as the
/// `Index`th card.
public sealed record CarryIntoSplit(Guid SpaceId, int Index) : CarryTarget {
    #region Variables

    internal override CarryIntoSplit? SplitInsertion => this;

    #endregion

    #region Actions - Landing

    internal override bool IsOffered(CarryLift lift) => lift.Targets.Split is not null;

    internal override Rejection? Refusal(CarryLift lift, Func<SidebarLandingPlace, Rejection?> check) =>
        lift.Targets.Split?.Refusal;

    internal override CarryShape? Shape(CarryShape? resting) => CarryShape.Card;

    /// As the card beside the tab the page shows, which the cards on show
    /// belong to, while they show the lift's own Space.
    internal override SidebarLandingPlace? Place(CarryLift lift) =>
        SpaceId == lift.SpaceId && lift.Targets.Split is { } split ? new SidebarSplitSlot(split.TabId, Index) : null;

    #endregion
}
