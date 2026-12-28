using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a window's sidebar has picked once `Step` was done to `Current`, over
/// `Rows`, which are what the sidebar lists now, in the order it shows them,
/// while the window shows the tab `Shown`. The window keeps the answer: the
/// picks are its own and never saved.
public sealed record StepSidebarSelection(IReadOnlyList<SelectableRow> Rows, SidebarSelection Current, SelectionStep Step, CarryRowId? Shown)
    : Query<SidebarSelection> {
    #region Actions - Answering

    internal override SidebarSelection Answer(CrestApp app) {
        var rows = new SelectableRows([.. Rows.Where(row => row.Items.Count > 0)]);
        return Step.From(rows.Keeping(Current), rows, Shown);
    }

    #endregion
}
