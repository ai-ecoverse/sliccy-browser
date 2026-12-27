namespace CrestCore.Contracts;

/// One part of a tab row a carry may land around: before or after the tab,
/// splitting with it at `Index` among its split's `Slots` with the carried
/// tab in `CarriedSlot`, or folding with it into a new folder. `Label` names
/// what letting go there makes.
public sealed record CarryTabPart(Guid TabId, bool MakesFolder, int? Index, int Slots, int CarriedSlot, SidebarChromeLabel Label) {
    #region Actions - Landing

    /// Whether `targets` offers the part: a folder around the tab, or a split
    /// beside it.
    internal bool IsOfferedBy(DropTargetList targets) =>
        (MakesFolder ? targets.FolderAroundTabIds : targets.SplitBesideTabIds).Contains(TabId);

    /// Where `PlaceSidebarLift` lands a carry let go over the part: a folder
    /// around the tab, or a split beside it.
    internal SidebarLandingPlace Place => MakesFolder ? new SidebarTabCentre(TabId) : new SidebarTabSide(TabId, Index);

    #endregion
}
