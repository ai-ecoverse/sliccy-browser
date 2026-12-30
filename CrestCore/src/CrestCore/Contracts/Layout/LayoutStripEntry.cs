using CrestCore.Application;

namespace CrestCore.Contracts;

/// One entry of the open tabs across a bar: a tab's chip, a folder's heading
/// with what its band shows after it, or a split's outline round its
/// tabs. Each says how many of its chips take an equal share of the
/// strip's room and how wide the rest of it draws.
[ContractUnion]
public abstract record LayoutStripEntry {
    #region Abstract Methods

    /// How many of its chips take a share of the strip's room.
    internal abstract int Shares { get; }

    /// How wide it draws besides its chips that take a share, with their
    /// titles while `showsTitles`.
    internal abstract double FixedWidth(bool showsTitles);

    #endregion

    #region Actions - Measuring

    /// How wide each folder's heading in it draws, with titles while
    /// `showsTitles`.
    internal virtual IEnumerable<LayoutStripHeading> Headings(bool showsTitles) => [];

    /// How wide `entries` draw in a row besides their shares, the gaps
    /// between them included.
    internal static double FixedWidth(IReadOnlyList<LayoutStripEntry> entries, bool showsTitles) =>
        Math.Max(0, entries.Count - 1) * LayoutPieceKind.GapPoints + entries.Sum(entry => entry.FixedWidth(showsTitles));

    #endregion
}

/// A tab's chip, which takes a share.
public sealed record LayoutStripTab : LayoutStripEntry {
    #region Variables

    internal override int Shares => 1;

    #endregion

    #region Actions - Measuring

    internal override double FixedWidth(bool showsTitles) => 0;

    #endregion
}

/// The heading of the folder `Id`, `TitledWidth` wide with its name, and the
/// band it leads, which shows `Items` after it: everything the folder holds
/// while it `IsOpen`, or the tabs it keeps on screen while it is closed. A
/// closed folder that keeps none is its heading alone.
public sealed record LayoutStripFolder(Guid Id, double TitledWidth, bool IsOpen, IReadOnlyList<LayoutStripEntry> Items)
    : LayoutStripEntry {
    #region Variables

    internal override int Shares => Items.Sum(item => item.Shares);

    #endregion

    #region Actions - Measuring

    internal override double FixedWidth(bool showsTitles) {
        var heading = HeadingWidth(showsTitles);
        if (!IsOpen && Items.Count == 0) return heading;
        var band = 2 * LayoutOpenTabs.BandInset;
        if (Items.Count == 0) return heading + band;
        return heading + band + LayoutPieceKind.GapPoints + FixedWidth(Items, showsTitles);
    }

    internal override IEnumerable<LayoutStripHeading> Headings(bool showsTitles) =>
        [new(Id, HeadingWidth(showsTitles)), .. Items.SelectMany(item => item.Headings(showsTitles))];

    /// With titles, its name's width, as wide as a folder's heading gets at
    /// most; without, its symbol's.
    private double HeadingWidth(bool showsTitles) =>
        showsTitles ? Math.Min(LayoutOpenTabs.FolderMaximumWidth, TitledWidth) : LayoutOpenTabs.LeastShare;

    #endregion
}

/// A split of `Tabs` tabs: its stacked icons, then its tabs, which take a
/// share each or stand as their favicons while it `IsCollapsed`, inside its
/// outline.
public sealed record LayoutStripSplit(int Tabs, bool IsCollapsed) : LayoutStripEntry {
    #region Variables

    internal override int Shares => IsCollapsed ? 0 : Tabs;

    #endregion

    #region Actions - Measuring

    internal override double FixedWidth(bool showsTitles) =>
        2 * LayoutOpenTabs.BandInset + LayoutOpenTabs.LeastShare + LayoutPieceKind.GapPoints * Tabs
        + (IsCollapsed ? LayoutOpenTabs.LeastShare * Tabs : 0);

    #endregion
}
