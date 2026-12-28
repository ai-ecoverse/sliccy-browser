namespace CrestCore.Contracts;

/// What one click takes in a sidebar: a tab, a folder, or every tab of a split.
public sealed record SelectableRow(IReadOnlyList<CarryRowId> Items);

/// The rows a person picked in a window's sidebar, which the window keeps and
/// the core steps on. A range grows from `Anchor`, over the picks
/// `RangeBase` held when it began, and the arrow keys move on from `Focus`. A
/// plain click only marks its row for a later range, so the picks show and
/// take actions once the selection `IsEngaged`.
public sealed record SidebarSelection(IReadOnlyList<CarryRowId> Picked, CarryRowId? Anchor, CarryRowId? Focus, bool IsEngaged,
    IReadOnlyList<CarryRowId>? RangeBase) {
    #region Static Variables

    internal static readonly SidebarSelection None = new([], null, null, false, null);

    #endregion
}
