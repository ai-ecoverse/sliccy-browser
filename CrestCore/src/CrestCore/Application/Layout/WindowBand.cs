using CrestCore.Contracts;

namespace CrestCore.Application;

/// The band along a window's top that keeps room for the window's buttons
/// where the layout opens no top bar, as the pass resolves it: the pieces the
/// sidebar gives it while it hides, how far in from the window's edge those
/// reach, how far it stops short of the window's two edges, and whether it
/// hides.
internal sealed record WindowBand(IReadOnlyList<LayoutPiece> Lead, double LeadWidth, double StartInset, double EndInset, bool Hides) {
    #region Static Variables

    /// How deep it stands: a row of chrome.
    public const double Depth = LayoutPieceKind.RowPoints;

    #endregion

    #region Variables

    /// How much of the window's height it takes from the page.
    public double Reserve => Hides ? 0 : Depth;

    #endregion

    #region Actions - Placing

    /// How the band stands in `window`.
    public LayoutCaptionBand Placed(LayoutFrame window) =>
        new(LayoutEdge.Top.Strip(window.Inset(leading: StartInset, trailing: EndInset), Depth), Reserve, Lead, LeadWidth);

    #endregion
}
