namespace CrestCore.Contracts;

/// A split shown as one row, lifted with its tabs `MemberTabIds`. It lands in
/// a list of tabs that holds splits, folds around any tab of another, and
/// joins its own Space's cards.
public sealed record CarriedSplit(Guid GroupId, IReadOnlyList<Guid> MemberTabIds) : CarriedItem {
    #region Variables

    internal override CarryRowId Row => new(SidebarRowKind.Split, GroupId);

    internal override bool MorphsIntoTarget => false;

    #endregion

    #region Actions - Landing

    internal override bool AcceptedAloneBy(CarrySection section) => section.Tabs?.HoldsSplits ?? false;

    internal override bool FoldsAroundAlone(Guid tabId) => !MemberTabIds.Contains(tabId);

    internal override bool JoinsCardsAlone(bool sameSpace) => sameSpace;

    #endregion
}
