using CrestCore.Contracts;

namespace CrestCore.Application;

/// The room each edge has in a window arranged by touch, counted from the
/// window's leading side. The layout's own sides are the window's left and
/// right, whichever way it reads.
internal sealed record TouchGround(TouchWindowPlacement Placement, TouchEditorFacts Editor) {
    #region Static Variables

    /// How far in from a closed edge a carried piece opens it, and once it has,
    /// how far in it keeps it.
    private const double ClosedReach = 30;
    private const double OpenedReach = 96;

    /// How much further in an open edge that has the piece keeps it, so it
    /// doesn't flicker at the border, and how far a bar reaches into the page
    /// for a row of its own there.
    private const double Slack = 24;

    #endregion

    #region Variables

    /// Whether the system's column runs across the window's top, as it does
    /// while the window stands upright.
    public bool ColumnRunsAcross => Editor.Column is { } column && column.Width > column.Height;

    #endregion

    #region Actions - Reading

    /// The side along `edge`, or null where it is closed or no side.
    public TouchSidePlacement? Side(LayoutEdge edge) =>
        Placement.Sidebar?.Edge == edge ? Placement.Sidebar : Placement.OtherSide?.Edge == edge ? Placement.OtherSide : null;

    /// The bar along `edge`, or null where it is closed or no bar.
    public TouchBarPlacement? Bar(LayoutEdge edge) =>
        Placement.Top?.Edge == edge ? Placement.Top : Placement.Bottom?.Edge == edge ? Placement.Bottom : null;

    /// Whether the side along `edge` stands where the window reads from.
    private bool StartsWindow(LayoutEdge edge) => (edge == LayoutEdge.Leading) != Editor.ReadsRightToLeft;

    #endregion

    #region Actions - Aiming

    /// The edge a piece carried to `point` goes to, or null over the page.
    /// `held` is the one it went to until now. The system's column may stand
    /// beside a side, and the sides hold the window's corners.
    public LayoutEdge? Edge(CarryPoint point, LayoutEdge? held) =>
        LayoutEdge.All.OrderBy(edge => edge == Placement.Column?.Edge ? 0 : edge.IsSide ? 1 : 2)
            .FirstOrDefault(edge => Catchment(edge, isHeld: edge == held).Contains(point.X, point.Y));

    /// Where a carried piece goes to `edge`, which has it already where it
    /// `isHeld`.
    private LayoutFrame Catchment(LayoutEdge edge, bool isHeld) {
        var room = Room(edge);
        if (edge == Placement.Column?.Edge) return isHeld ? room.Grown(Slack, Slack) : room;
        var isOpen = Side(edge) is not null || Bar(edge) is not null;
        var reach = isOpen ? (isHeld || !edge.IsSide ? Slack : 0) : isHeld ? OpenedReach : ClosedReach;
        if (!edge.IsSide) return edge == LayoutEdge.Top ? room.Inset(bottom: -reach) : room.Inset(top: -reach);
        return StartsWindow(edge) ? room.Inset(trailing: -reach) : room.Inset(leading: -reach);
    }

    #endregion

    #region Actions - Measuring

    /// The room `edge` has, out to the window's own: the system's column where
    /// the device draws it, and what lies past the page anywhere else.
    public LayoutFrame Room(LayoutEdge edge) {
        if (edge == Placement.Column?.Edge) return Editor.Column ?? LayoutFrame.Zero;
        var (window, page) = (Editor.Window, Editor.Page);
        if (!edge.IsSide) return edge == LayoutEdge.Top
            ? page with { Y = window.Y, Height = page.Y - window.Y } : page with { Y = page.MaxY, Height = window.MaxY - page.MaxY };
        return StartsWindow(edge)
            ? window with { Width = page.X - window.X } : window with { X = page.MaxX, Width = window.MaxX - page.MaxX };
    }

    /// The room along `edge` that what stands there may fill, in from its ends.
    public LayoutFrame Reach(LayoutEdge edge) {
        var room = Room(edge);
        if (Side(edge) is { } side) return side.IsRail ? room : room.Grown(-LayoutGrid.Inset, 0);
        if (Bar(edge) is not { } bar) return room;
        double Inset(bool atStart) => LayoutEdge.All.Any(side => side.IsSide && StartsWindow(side) == atStart && Side(side) is not null)
            ? TouchLayoutSizes.BarInsetBesideSide : TouchLayoutSizes.BarInset;
        return room.Inset(leading: Inset(atStart: true) + bar.StartInset, trailing: Inset(atStart: false));
    }

    #endregion
}
