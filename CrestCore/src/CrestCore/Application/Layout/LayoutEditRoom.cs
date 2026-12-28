using CrestCore.Contracts;

namespace CrestCore.Application;

/// What a layout edit measures by: the columns of the device's sides, the rows
/// its pinned tiles stand in, and how wide the window draws a wide sidebar,
/// where it is known, which each window keeps for itself.
internal sealed record LayoutEditRoom(LayoutColumns Columns, LayoutPinRows PinRows, double? SidebarWidth) {
    #region Static Variables

    /// The pinned tiles where a person's own sizes aren't known, as a kept
    /// layout is repaired before any window opens.
    private static readonly LayoutPinRows DesignedPins =
        new(Requested: 4, MinimumTileWidth: 48, TileSpacing: LayoutGrid.DesignedGap, TileInset: 0);

    #endregion

    #region Actions - Making

    /// What stands for a person's own sizes on a device of `sizes` where none
    /// are known.
    public static LayoutEditRoom Designed(LayoutSizes sizes) => new(sizes.Columns(sizes.DesignedGap), DesignedPins, SidebarWidth: null);

    #endregion

    #region Actions - Counting

    /// How many columns a side `width` wide holds: one down a rail.
    public int ColumnCount(double width) => LayoutEdge.IsRailWidth(width) ? 1 : Columns.Across(width).Count;

    /// How wide a side of its own as wide as `breadth` columns of one
    /// `sideWidth` wide would stand, or `sideWidth` where none are named.
    public double Reach(int breadth, double sideWidth) =>
        breadth > 0 ? Math.Min(sideWidth, Columns.Across(sideWidth).Span(breadth) + 2 * Columns.Sizes.Inset) : sideWidth;

    /// How wide `region`, a side of `layout`, stands in the window: a wide
    /// sidebar as the window keeps it, and any other as the layout says.
    public double Width(LayoutRegion region, DeviceLayout layout) =>
        SidebarWidth is { } width && !region.IsRail && region.Edge == layout.Sidebar?.Edge ? width : region.Extent;

    #endregion
}
