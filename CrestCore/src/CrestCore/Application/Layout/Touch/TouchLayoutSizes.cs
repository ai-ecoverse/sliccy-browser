using CrestCore.Contracts;

namespace CrestCore.Application;

/// The sizes the wide touch window is laid out at, in points. They are apart
/// from the Mac's, which are made for a pointer.
internal static class TouchLayoutSizes {
    #region Static Variables

    /// A button, the room between two across a bar and across a side's row, and
    /// how wide a rail of them stands.
    public const double Button = 44;
    public const double BarGap = 6;
    public const double SideGap = LayoutGrid.TouchGap;
    public const double Rail = 64;

    /// The room a bar keeps from the window's edge, and from a side.
    public const double BarInset = 12;
    public const double BarInsetBesideSide = 4;

    /// The room between two lines down a wide side, and so between two rows of a
    /// piece that stands several tall there.
    public const double LineGap = 8;

    /// The least width of an address field or a strip of tabs.
    public const double Field = 170;

    /// A pinned tab in a bar.
    public const double Pin = 42;

    /// Now Playing in a bar with room for its title.
    public const double Media = 176;

    /// The Spaces a bar shows side by side before the rest scroll.
    public const int SpacesInBar = 3;

    /// What a side's row takes beside its pieces: the side's insets, and enough
    /// over them that the last button never clips.
    public const double SideRowInsets = 20;

    /// The narrowest and the widest a wide side stands, and the widest beside
    /// the system's column.
    public const double LeastSide = LayoutEdge.SidebarMinimumWidth;
    public const double MostSide = 460;
    public const double MostSideBesideColumn = 420;

    /// How narrow a side is dragged before it settles as a rail, and closed.
    public const double SettlesAsRail = 150;
    public const double SettlesClosed = 36;

    /// The room the page keeps before a side gives way.
    public const double LeastPage = 320;

    #endregion
}
