using CrestCore.Contracts;

namespace CrestCore.Application;

/// The sizes a device's layouts stand on, in points: how wide a side starts
/// and about how wide its columns are, how far those keep from its ends, and how narrow
/// and how wide a side may stand. A platform names its own, so one set of
/// rules lays out a window for a pointer and for a finger.
internal sealed class LayoutSizes {
    #region Static Variables

    /// The sizes made for a pointer.
    public static readonly LayoutSizes Pointer = new(standardSide: LayoutEdge.StandardSideWidth, designedGap: LayoutGrid.DesignedGap,
        designedColumn: (LayoutEdge.StandardSideWidth - 2 * LayoutGrid.Inset - (LayoutGrid.StandardCount - 1) * LayoutGrid.DesignedGap)
            / LayoutGrid.StandardCount,
        columnTurn: 0.5, inset: LayoutGrid.Inset, rail: LayoutEdge.RailMinimumWidth, leastWide: LayoutEdge.WideMinimumWidth,
        mostWide: LayoutEdge.WideMaximumWidth, sizesByContent: false);

    /// The sizes made for a finger: a column is never narrower than a button,
    /// and a piece stands as large as what it holds until a person sizes it.
    public static readonly LayoutSizes Touch = new(standardSide: LayoutEdge.StandardSideWidth, designedGap: TouchLayoutSizes.SideGap,
        designedColumn: TouchLayoutSizes.Button, columnTurn: 0, inset: LayoutGrid.Inset, rail: TouchLayoutSizes.Rail,
        leastWide: TouchLayoutSizes.LeastSide, mostWide: TouchLayoutSizes.MostSide, sizesByContent: true);

    #endregion

    #region Variables

    /// The width a wide side starts at.
    public double StandardSide { get; }

    /// The gap between columns at the standard spacing.
    public double DesignedGap { get; }

    /// How far the columns stand in from each end of a side or a bar.
    public double Inset { get; }

    /// How wide a rail settles.
    public double Rail { get; }

    /// The narrowest and the widest a wide side is.
    public double LeastWide { get; }
    public double MostWide { get; }

    /// A column's width in the standard side at the standard spacing.
    public double DesignedColumn { get; }

    /// How much of a column a width falls short of when it still holds it,
    /// each column then narrower than designed.
    public double ColumnTurn { get; }

    /// Whether a piece stands as large as what it holds until a person sizes
    /// it, so the layout keeps which they did.
    public bool SizesByContent { get; }

    #endregion

    #region Constructors

    private LayoutSizes(double standardSide, double designedGap, double designedColumn, double columnTurn, double inset, double rail,
        double leastWide, double mostWide, bool sizesByContent) {
        StandardSide = standardSide;
        DesignedGap = designedGap;
        Inset = inset;
        Rail = rail;
        LeastWide = leastWide;
        MostWide = mostWide;
        DesignedColumn = designedColumn;
        ColumnTurn = columnTurn;
        SizesByContent = sizesByContent;
    }

    #endregion

    #region Actions - Making

    /// The columns these sizes give, `gap` apart.
    public LayoutColumns Columns(double gap) => new(this, gap);

    #endregion
}
