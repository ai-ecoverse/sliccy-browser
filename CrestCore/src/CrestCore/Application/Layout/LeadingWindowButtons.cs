using CrestCore.Contracts;

namespace CrestCore.Application;

/// The Mac's window buttons: a piece every layout keeps once, first on the
/// window's top edge, which the system draws where the piece stands.
internal sealed class LeadingWindowButtons : WindowButtonsRule {
    #region Variables

    public override LayoutPieceKind Lead => LayoutPieceKind.WindowButtons;

    public override bool TogglesSidebarAtFoot => false;

    public override double CornerWidth => 0;

    #endregion

    #region Actions - Checking

    /// Everything but Crest's menu, which the Mac's menu bar has.
    public override bool Offers(LayoutPieceKind kind) => kind != LayoutPieceKind.AppMenu;

    /// The buttons stand first in the top bar, in a wide side's first row
    /// that reaches the window's top, or in a top corner of its own.
    public override LayoutProblem? Problem(DeviceLayout layout) =>
        layout.Regions.Any(region => StartsWithButtons(region) && ReachesWindowTop(region, layout)) || layout.Corners.Any(StartsWithButtons)
            ? null : LayoutProblem.WindowButtonsPlace;

    /// Whether the buttons stand first in `region`'s first row, which a bar
    /// must be the top one and a side must be wide for.
    private static bool StartsWithButtons(LayoutRegion region) {
        if (region.Edge.IsSide ? region.Extent < LayoutEdge.WideMinimumWidth : region.Edge != LayoutEdge.Top) return false;
        return region.Items.FirstOrDefault() is LayoutRow { StartsWithWindowLead: true };
    }

    /// Whether the buttons stand first in `corner`, a top one of its own.
    private static bool StartsWithButtons(LayoutCornerRegion corner) =>
        corner.Owner.HoldsPieces && corner.Corner.Bar == LayoutEdge.Top && corner.Items.FirstOrDefault()?.LeadsWindow == true;

    /// Whether `region` reaches the window's top: a bar does, and so does a
    /// side that holds its top corner, or gives it to a top bar that holds
    /// nothing.
    private static bool ReachesWindowTop(LayoutRegion region, DeviceLayout layout) {
        if (!region.Edge.IsSide) return true;
        var corner = layout.Corner(LayoutCorner.All.First(corner => corner.Side == region.Edge && corner.Bar == LayoutEdge.Top));
        return !corner.Owner.TakesFromSide || (!corner.Owner.HoldsPieces && !layout.Region(LayoutEdge.Top).IsOpen);
    }

    #endregion

    #region Actions - Laying out

    /// None: a sidebar's head holds the buttons, so it keeps its corner.
    public override IReadOnlyList<LayoutCornerRegion> Corners(IReadOnlyList<LayoutRegion> regions) => [];

    /// None: they stand where their piece does.
    public override WindowButtonsPlacement? Stand(WindowLayoutPass pass) => null;

    #endregion
}
