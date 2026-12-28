namespace CrestCore.Contracts;

/// The columns a width holds, which every piece across a side or a bar stands
/// on: as many as fit at about the designed column's width, `Inset` in from
/// each end and `Gap` apart. A bar carries the sidebar's columns across the
/// page, so a piece is as wide in a bar as in the side.
public sealed record LayoutGrid(int Count, double Column, double Gap) {
    #region Static Variables

    /// How far the columns stand in from each end.
    public const double Inset = 8;

    /// The gap between columns at the standard spacing.
    public const double DesignedGap = 8;

    /// The narrowest gap the tightest spacing leaves.
    public const double LeastGap = 2;

    /// The gap between columns, and between two buttons of a side's row, where
    /// a person arranges a window by touch.
    public const double TouchGap = 4;

    /// How many columns the standard side holds.
    public const int StandardCount = 6;

    /// How many columns the narrowest sidebar holds: the window's buttons,
    /// the sidebar's own, and the group of back, forward and reload.
    public const int LeastSidebarCount = 5;

    #endregion

    #region Variables

    /// From one column's start to the next one's.
    public double Pitch => Column + Gap;

    /// The columns as a piece that stands on them is sized by them.
    internal LayoutGridFacts Facts => new(Count, Gap, Pitch);

    #endregion

    #region Actions - Measuring

    /// How wide `columns` columns stand, with the gaps between them.
    public double Span(int columns) => columns <= 0 ? 0 : columns * Column + (columns - 1) * Gap;

    #endregion
}
