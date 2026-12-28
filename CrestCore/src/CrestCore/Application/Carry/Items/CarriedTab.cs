namespace CrestCore.Contracts;

/// A tab lifted from its row. It lands in any list of tabs, folds or splits
/// around any other tab, and joins its own Space's cards.
public sealed record CarriedTab(Guid TabId) : CarriedItem {
    #region Variables

    internal override CarryRowId Row => new(SidebarRowKind.Tab, TabId);

    internal override bool MorphsIntoTarget => true;

    internal override bool TakesTileSlot => true;

    internal override bool PassesByPointer => true;

    #endregion

    #region Actions - Landing

    internal override bool AcceptedAloneBy(CarrySection section) => section.Tabs is not null;

    internal override bool FoldsAroundAlone(Guid tabId) => tabId != TabId;

    internal override bool JoinsCardsAlone(bool sameSpace) => sameSpace;

    #endregion
}
