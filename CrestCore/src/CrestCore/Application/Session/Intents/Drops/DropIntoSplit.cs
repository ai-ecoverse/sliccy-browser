using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Drops the lift on the cards a window shows, joining the split of
/// `TargetTabId`, the tab it shows, as the card at `Index` or after the others,
/// or on a side of that tab's row in the sidebar. One tab joins as `JoinSplit`
/// joins it; any other lift as `SplitTabs` joins it. Refused with
/// `PinnedTabsStayPut` for a lift of several pinned tabs.
public sealed record DropIntoSplit(Guid WorkspaceId, Guid WindowId, Guid SpaceId, TabSelection Selection, Guid TargetTabId, int? Index)
    : SidebarDrop(WorkspaceId, WindowId, SpaceId, Selection) {
    #region Variables

    /// Whether the drop lands on a side of the target's row in the sidebar,
    /// where a split with a saved tab forms in Saved, in its place, rather
    /// than from open copies. Only the core sets it.
    internal bool JoinsInPlace { get; init; }

    #endregion

    #region Actions - Session

    internal override SessionIntent Committed(NativeSessionAuthority.Lift lift, IIdSource ids) {
        if (lift.Alone is { } tab)
            return new JoinSplit(WorkspaceId, WindowId, SpaceId, tab.Id, TargetTabId, Index) { JoinsInPlace = JoinsInPlace };
        return lift.PinsOnly
            ? throw new Rejected(new PinnedTabsStayPut())
            : new SplitTabs(WorkspaceId, WindowId, SpaceId, Selection, TargetTabId, Index) { JoinsInPlace = JoinsInPlace };
    }

    #endregion
}
