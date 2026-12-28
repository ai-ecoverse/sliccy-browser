using CrestCore.Contracts;

namespace CrestCore.Application;

/// The newest downloads, listed out of the Library or Downloads button.
///
/// While the button piles up new files, the list lies over the button, the
/// middle of its nearest row on the button's, so the newest file rises into
/// it; beside a rail it stands level with the button too. Otherwise it
/// stands just clear of the button. Either way it keeps within its region's
/// margins.
internal sealed class LayoutLibraryList(LayoutButtonListFacts facts, double nearestRowHeight, bool piles)
    : LayoutButtonList(facts) {
    #region Static Variables

    /// The room between the list's edges and its rows, and between the list
    /// and the button it stands clear of.
    private static double Inset => DesignSpacing.ExtraSmall.Points;
    private static double Gap => DesignSpacing.ExtraSmall.Points;

    #endregion

    #region Variables

    /// Where the list's edge nearest the button lies.
    private double NearEdge {
        get {
            if (!piles && !IsBeside) return GrowsUp ? Control.Y - Gap : Control.MaxY + Gap;
            var reach = (nearestRowHeight / 2) + Inset;
            return GrowsUp ? Math.Min(Control.MidY + reach, Facts.Height - Margin) : Math.Max(Control.MidY - reach, Margin);
        }
    }

    #endregion

    #region Actions - Placing

    /// Where the list stands beside its button.
    internal LayoutLibraryListPlacement Placed() => new(X, Width, NearEdge, GrowsUp, Inset);

    #endregion
}
