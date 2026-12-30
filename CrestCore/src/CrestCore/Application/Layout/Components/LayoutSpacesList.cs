using CrestCore.Contracts;

namespace CrestCore.Application;

/// The Space Selector's list of `spaces` Spaces. The Selector is a field, so
/// its list keeps the field's width and place wherever it stands, a bar
/// included, widened to what a list of names needs.
internal sealed class LayoutSpacesList(LayoutButtonListFacts facts, int spaces) : LayoutPlateList(facts) {
    #region Static Variables

    /// How wide a list of names stands at least.
    private const double LeastWidth = 212;

    /// How far the rows stand inside the plate, and from one another.
    private const double Inset = 6;
    private static double RowGap => DesignSpacing.ExtraExtraSmall.Points;

    #endregion

    #region Variables

    protected override double RowHeight => 32;

    protected override double ContentHeight => (spaces * RowHeight) + (Math.Max(spaces - 1, 0) * RowGap) + (2 * Inset);

    protected override bool Drops => false;

    protected override double Width => Math.Max(Control.Width, LeastWidth);

    protected override double AlongSide => Width > Control.Width ? Within(Control.X) : Control.X;

    #endregion

    #region Actions - Placing

    /// Where the list stands once grown out of its field, and its rows in it.
    internal LayoutSpacesListPlacement Placed() => new(Grown(), RowHeight, RowGap, Inset);

    #endregion
}
