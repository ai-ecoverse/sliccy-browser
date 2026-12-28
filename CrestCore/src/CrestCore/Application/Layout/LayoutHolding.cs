using CrestCore.Contracts;

namespace CrestCore.Application;

/// Works out how far a window and its sidebar may widen or narrow before
/// anything in the window changes place, from every choice the layout makes
/// between two lengths. The window is `width` wide now, and its sidebar
/// `sidebar`.
internal sealed class LayoutHolding(double width, double sidebar) {
    #region Static Variables

    /// The growth below which a length counts as staying, for rounding.
    private const double StillGrowth = 1e-9;

    #endregion

    #region Variables

    private (double Least, double Most) widths = (0, double.PositiveInfinity);
    private (double Least, double Most) sidebars = (0, double.PositiveInfinity);

    /// The widths between which every choice so far comes out the same.
    public LayoutHold Hold => new(widths.Least, widths.Most, sidebars.Least, sidebars.Most);

    #endregion

    #region Actions - Choosing

    /// Notes that something changes place where `margin` falls below nothing,
    /// or rises to it.
    public void Turns(LayoutLength margin) {
        widths = Narrowed(widths, width, margin.Value, margin.ByWindow);
        sidebars = Narrowed(sidebars, sidebar, margin.Value, margin.BySidebar);
    }

    /// The longer of the two.
    public LayoutLength Longer(LayoutLength one, LayoutLength other) {
        Turns(one - other);
        return one.Value >= other.Value ? one : other;
    }

    /// The shorter of the two.
    public LayoutLength Shorter(LayoutLength one, LayoutLength other) {
        Turns(other - one);
        return one.Value <= other.Value ? one : other;
    }

    /// `range` round `at`, no farther than where a margin of `value` there
    /// that grows by `growth` for each point changes sign.
    private static (double Least, double Most) Narrowed((double Least, double Most) range, double at, double value, double growth) {
        if (Math.Abs(growth) < StillGrowth) return range;
        var turn = at - value / growth;
        return value >= 0 == growth > 0 ? (Math.Max(range.Least, turn), range.Most) : (range.Least, Math.Min(range.Most, turn));
    }

    #endregion
}
