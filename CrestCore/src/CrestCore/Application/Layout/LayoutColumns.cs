using CrestCore.Contracts;

namespace CrestCore.Application;

/// The columns a device's sides and bars stand their pieces on, `Gap` apart:
/// how many a width holds, how wide some of them are, and the widths a side
/// settles at on a whole number of them.
internal sealed record LayoutColumns(LayoutSizes Sizes, double Gap) {
    #region Static Variables

    /// A pointer's columns at the standard spacing, which a piece's own least
    /// width is told in.
    public static readonly LayoutColumns Designed = LayoutSizes.Pointer.Columns(LayoutGrid.DesignedGap);

    #endregion

    #region Variables

    /// The standard side's columns.
    public LayoutGrid Standard => Across(Sizes.StandardSide);

    /// The widths a side settles at, as a bar settles at a whole number of
    /// rows: a rail, then a wide side at each count of columns from two that a
    /// wide side may hold.
    public IReadOnlyList<double> SideWidths => [
        Sizes.Rail,
        .. Enumerable.Range(2, LayoutPiece.MaximumBreadth * 2).Select(Width)
            .TakeWhile(width => width <= Sizes.MostWide).Where(width => width >= Sizes.LeastWide)
    ];

    #endregion

    #region Actions - Making

    /// The columns `width` holds.
    public LayoutGrid Across(double width) {
        var usable = Math.Max(0, width - 2 * Sizes.Inset);
        var count = Math.Max(1, (int)Math.Floor((usable + Gap) / (Sizes.DesignedColumn + Gap) + Sizes.ColumnTurn));
        return new(count, Math.Max(0, (usable - (count - 1) * Gap) / count), Gap);
    }

    #endregion

    #region Actions - Measuring

    /// The fewest designed columns that reach `width`.
    public int Reaching(double width) => Math.Max(1, (int)Math.Ceiling((width + Gap - 0.5) / (Sizes.DesignedColumn + Gap)));

    /// The narrowest width that still holds `columns` columns.
    public double Floor(int columns) => columns <= 0 ? 0 : Math.Ceiling(Reach(columns - Sizes.ColumnTurn));

    /// The width that holds `columns` designed columns exactly.
    public double Width(int columns) => Math.Ceiling(Reach(columns));

    /// How wide `columns` designed columns stand, part of one counted as that
    /// much of it.
    public double Reach(double columns) => 2 * Sizes.Inset + columns * (Sizes.DesignedColumn + Gap) - Gap;

    /// The width a side settles at nearest `width`, or closed short of half a
    /// rail, where only a side that holds nothing may stand.
    public double Settled(double width) =>
        !(width >= Sizes.Rail / 2) ? 0 : SideWidths.MinBy(settled => Math.Abs(settled - width));

    #endregion
}
