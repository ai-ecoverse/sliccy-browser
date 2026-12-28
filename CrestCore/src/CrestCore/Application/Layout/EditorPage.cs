using CrestCore.Contracts;

namespace CrestCore.Application;

/// The page's place in a window `width` wide while its layout is edited: the
/// editor's own controls stand in the middle of `page`, and the grip of each
/// closed edge in the band round them.
internal sealed class EditorPage(LayoutFrame page, double width) {
    #region Static Variables

    /// How deep the grip that opens an edge stands.
    private const double GripDepth = 28;

    /// The narrowest window whose controls stand well in from the page.
    private const double Roomy = 1100;

    #endregion

    #region Variables

    /// How deep the band round the controls is: as far as a window frames its
    /// page, and a little more, less of it in a narrow window.
    public double Band { get; } = DesignSpacing.Small.Points + (width < Roomy ? DesignSpacing.ExtraExtraLarge : DesignSpacing.Section).Points;

    /// Where the controls stand, drawn in to nothing about the page's middle
    /// where it has no room for the band.
    public LayoutFrame Tray => page.Grown(-Math.Min(Band, page.Width / 2), -Math.Min(Band, page.Height / 2));

    /// Where each edge's grip stands, in the middle of the band along it.
    public IReadOnlyList<StandingOpening> Openings => [.. LayoutEdge.All.Select(edge => new StandingOpening(edge, Grip(edge)))];

    #endregion

    #region Actions - Measuring

    private LayoutFrame Grip(LayoutEdge edge) {
        var starts = edge == LayoutEdge.Leading || edge == LayoutEdge.Top;
        return edge.IsSide
            ? new LayoutFrame(starts ? page.X + Band / 2 : page.MaxX - Band / 2, page.MidY, 0, 0).Grown(GripDepth / 2, Tray.Height / 2)
            : new LayoutFrame(page.MidX, starts ? page.Y + Band / 2 : page.MaxY - Band / 2, 0, 0).Grown(Tray.Width / 2, GripDepth / 2);
    }

    #endregion
}
