using CrestCore.Contracts;

namespace CrestCore.Application;

/// The Extensions button's list of every extension the shown Space has. Its
/// rows are the engine's, `contentHeight` tall in all.
internal sealed class LayoutExtensionsList(LayoutButtonListFacts facts, double contentHeight) : LayoutPlateList(facts) {
    #region Static Variables

    /// How far the title stands from the header's ends, and from the button.
    private const double TitleInset = 14;
    private static double TitleGap => DesignSpacing.Small.Points;

    #endregion

    #region Variables

    protected override double RowHeight => 40;

    protected override double ContentHeight => contentHeight;

    #endregion

    #region Actions - Placing

    /// Where the list stands once grown out of its button, and the title in
    /// its header: on the wider side of the button, which keeps its place
    /// there, or across the header beside a rail.
    internal LayoutExtensionsListPlacement Placed() {
        var plate = Grown();
        var end = plate.Frame.Width - TitleInset;
        if (IsBeside) return new(plate, TitleInset, end - TitleInset);
        var before = Control.X - plate.Frame.X - TitleGap - TitleInset;
        var next = Control.MaxX - plate.Frame.X + TitleGap;
        return before > end - next
            ? new(plate, TitleInset, before)
            : new(plate, next, Math.Max(0, end - next));
    }

    #endregion
}
