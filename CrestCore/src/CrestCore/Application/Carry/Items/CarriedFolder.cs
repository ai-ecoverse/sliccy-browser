namespace CrestCore.Contracts;

/// A folder lifted with the rows inside it. It lands in a list that holds
/// folders, or among folders, and never folds around a tab or joins cards.
public sealed record CarriedFolder(Guid FolderId) : CarriedItem {
    #region Variables

    internal override CarryRowId Row => new(SidebarRowKind.Folder, FolderId);

    internal override bool MorphsIntoTarget => false;

    internal override bool CarriesContents => true;

    internal override bool NestsByIndent => true;

    #endregion

    #region Actions - Landing

    internal override bool AcceptedAloneBy(CarrySection section) => section.Tabs?.HoldsFolders ?? true;

    internal override bool FoldsAroundAlone(Guid tabId) => false;

    internal override bool JoinsCardsAlone(bool sameSpace) => false;

    #endregion
}
