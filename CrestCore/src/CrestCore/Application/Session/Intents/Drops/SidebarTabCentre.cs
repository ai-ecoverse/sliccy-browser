using CrestCore.Application;

namespace CrestCore.Contracts;

/// The centre of a saved or open tab `TabId` to make a new folder around, in
/// the tab's own section.
public sealed record SidebarTabCentre(Guid TabId) : SidebarLandingPlace {
    #region Actions - Dropping

    internal override SidebarDrop Drop(PlaceSidebarLift placement, NativeSessionAuthority workspace, SessionTurn turn) =>
        new DropAroundTab(placement.WorkspaceId, placement.WindowId, placement.SpaceId, placement.Selection, TabId);

    #endregion
}
