using CrestCore.Contracts;

namespace CrestCore.Application;

/// iPhone and iPad's window buttons: the system stands them over the window,
/// outside the layout, and says itself how much room they take. So they are no
/// piece of a layout, and nothing has to lead the window's top edge.
internal sealed class SystemWindowButtons : WindowButtonsRule {
    #region Variables

    public override LayoutPieceKind? Lead => null;

    public override bool TogglesSidebarAtFoot => false;

    public override double CornerWidth => 0;

    #endregion

    #region Actions - Checking

    /// Everything but the window's buttons, which the system stands, and
    /// Crest's menu and pinned extensions, which iPhone and iPad don't have.
    public override bool Offers(LayoutPieceKind kind) => kind != LayoutPieceKind.WindowButtons && kind != LayoutPieceKind.AppMenu
        && kind != LayoutPieceKind.PinnedExtensions;

    /// The open tabs, but not what plays: a Mac's piece also tells of an
    /// update, which iPhone and iPad leave to the App Store.
    public override bool Keeps(LayoutPieceKind kind) => kind != LayoutPieceKind.Widgets && base.Keeps(kind);

    /// None: no piece of the layout is the window's buttons.
    public override LayoutProblem? Problem(DeviceLayout layout) => null;

    #endregion

    #region Actions - Laying out

    /// None: a side keeps its corner, and starts beside or under the buttons.
    public override IReadOnlyList<LayoutCornerRegion> Corners(IReadOnlyList<LayoutRegion> regions) => [];

    /// None: the system draws them.
    public override WindowButtonsPlacement? Stand(WindowLayoutPass pass) => null;

    #endregion
}
