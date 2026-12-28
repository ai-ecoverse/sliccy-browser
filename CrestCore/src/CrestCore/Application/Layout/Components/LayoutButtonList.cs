using CrestCore.Contracts;

namespace CrestCore.Application;

/// A list a button opens over the region that holds it, toward the window's
/// free room: across the side that holds the button, beside a rail away from
/// the window's edge, or dropped from a button in a bar or the address
/// field, its end lined up with the button's toward the region's middle. It
/// grows up from a button in the lower half of its region, and down from one
/// in the upper half.
internal abstract class LayoutButtonList(LayoutButtonListFacts facts) {
    #region Static Variables

    /// The room kept between a list and its region's ends.
    protected static double Margin => DesignSpacing.Small.Points;

    #endregion

    #region Variables

    protected LayoutButtonListFacts Facts => facts;

    protected LayoutFrame Control => facts.Control;

    /// Whether the list drops clear of its button, in a bar or the address
    /// field, rather than standing over it.
    protected virtual bool Drops => facts.InBar;

    /// Whether the list opens beside its button's rail.
    protected bool IsBeside => !Drops && facts.Form.IsRail;

    /// Whether the list grows up from a button in the lower half of its
    /// region, as from a foot or a bottom bar, rather than down.
    protected bool GrowsUp => Control.MidY > facts.Height / 2;

    /// How wide the list stands beside a rail, and at most dropped from a bar.
    protected virtual double ApartWidth => 300;

    /// How wide the list stands: its set width beside a rail, at most that
    /// within the region's margins dropped from a bar, and otherwise across
    /// the side.
    protected virtual double Width =>
        IsBeside ? ApartWidth
        : Drops ? Math.Min(ApartWidth, Math.Max(Control.Width, facts.Width - (2 * Margin)))
        : Math.Max(Control.Width, facts.Width - (2 * Margin));

    /// Where the list's leading edge stands: beside the rail away from the
    /// window's edge, in from the side it spans, or with its end lined up
    /// with the button's toward the region's middle, within its margins.
    protected double X {
        get {
            if (IsBeside) return facts.OpensTrailing ? Control.MaxX + Margin : Control.X - Margin - Width;
            return Drops ? Within(Control.MidX > facts.Width / 2 ? Control.MaxX - Width : Control.X) : AlongSide;
        }
    }

    /// Where the list's leading edge stands where it neither drops nor opens
    /// beside a rail: in from the side it spans.
    protected virtual double AlongSide => Margin;

    #endregion

    #region Actions - Placing

    /// `x` as far as the list's width leaves it within the region's margins.
    protected double Within(double x) => Math.Min(Math.Max(Margin, x), Math.Max(Margin, facts.Width - Margin - Width));

    #endregion
}
