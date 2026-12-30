using CrestCore.Contracts;

namespace CrestCore.Application;

/// Windows' minimize, maximize and close buttons: three side by side in the
/// window's top right corner, whatever the layout holds, so they are no piece
/// of it. Crest's menu, which has no menu bar to stand in there, is the piece
/// every layout keeps instead.
internal sealed class CaptionWindowButtons : WindowButtonsRule {
    #region Static Variables

    /// How many buttons there are, and how wide each stands, as Windows draws
    /// them.
    private const int ButtonCount = 3;
    private const double ButtonWidth = 46;

    /// The room Windows browsers keep between their bar and the buttons.
    private const double Grab = 40;

    #endregion

    #region Variables

    public override LayoutPieceKind Lead => LayoutPieceKind.AppMenu;

    public override bool TogglesSidebarAtFoot => true;

    public override double CornerWidth => ButtonCount * ButtonWidth;

    public override double GrabWidth => Grab;

    public override bool HasTitleBar => true;

    /// The window moves only by what Crest says it does.
    public override bool MovesWindowByTop => false;

    #endregion

    #region Actions - Checking

    public override bool Offers(LayoutPieceKind kind) => kind != LayoutPieceKind.WindowButtons;

    /// None: no piece of the layout is the window's buttons.
    public override LayoutProblem? Problem(DeviceLayout layout) => null;

    #endregion

    #region Actions - Laying out

    /// The top corner of each side whose head holds no row, which an open
    /// top bar runs across: the bar starts and ends with what a window's top
    /// edge holds there.
    public override IReadOnlyList<LayoutCornerRegion> Corners(IReadOnlyList<LayoutRegion> regions) {
        if (!regions.Any(region => region.Edge == LayoutEdge.Top && region.IsOpen)) return [];
        return [.. LayoutCorner.All.Where(corner => corner.Bar == LayoutEdge.Top && regions.Any(region =>
                region.Edge == corner.Side && region.IsOpen && region.Items.FirstOrDefault() is not LayoutRow))
            .Select(corner => new LayoutCornerRegion(corner, LayoutCornerOwner.Bar, []))];
    }

    /// In the window's top right corner, as tall as a top bar's first row or
    /// as the band that stands without one. A window in full screen shows
    /// none.
    public override WindowButtonsPlacement? Stand(WindowLayoutPass pass) {
        if (pass.ButtonsWidth <= 0) return null;
        var height = pass.Band is null ? LayoutEdge.BarDepth(1) : WindowBand.Depth;
        return new(pass.Window.Trailing(pass.ButtonsWidth).Top(height), pass.HidesButtons, pass.Band?.Placed(pass.Window));
    }

    #endregion
}
