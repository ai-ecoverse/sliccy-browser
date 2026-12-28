using CrestCore.Contracts;

namespace CrestCore.Application;

/// A button's own plate grown into a list: a header over the button's own
/// row, a hairline, and rows that grow from there toward the free room. Down
/// a rail it opens beside the rail, its header level with the button. Where
/// it drops clear of the button it has no header. Its rows show as many as
/// its room holds, at least `LeastRows`, and the rest scroll.
internal abstract class LayoutPlateList(LayoutButtonListFacts facts) : LayoutButtonList(facts) {
    #region Static Variables

    /// The fewest rows a list shows before the rest scroll, and the most it
    /// shows in a bar, where the page lies under it: a half row more than
    /// ten, so a longer list shows it scrolls.
    private const int LeastRows = 3;
    private const double BarRows = 10.5;

    /// The line between the header and the rows.
    private const double Hairline = 1;

    /// The room between a button and the list that drops from it.
    private const double DropGap = 6;

    #endregion

    #region Variables

    /// How tall one of the list's rows stands, which its room is measured by.
    protected abstract double RowHeight { get; }

    /// How tall the rows stand in all.
    protected abstract double ContentHeight { get; }

    /// How tall the header stands with the line under it, or nothing where
    /// the list drops.
    private double HeaderHeight => Drops ? 0 : LayoutPieceKind.FieldPoints;
    private double HairlineHeight => Drops ? 0 : Hairline;

    /// Where the header's top stands, over the button's own row.
    private double HeaderTop => Control.MidY - (HeaderHeight / 2);

    /// How tall the rows may stand in the room from the button to where the
    /// list grows, or beside a rail in the whole region.
    private double RowsRoom {
        get {
            if (Drops) return (GrowsUp ? Control.Y : Facts.Height - Control.MaxY) - DropGap - Margin;
            var header = HeaderHeight + HairlineHeight;
            if (IsBeside) return Facts.Height - (2 * Margin) - header;
            return (GrowsUp ? HeaderTop + HeaderHeight : Facts.Height - HeaderTop) - Margin - header;
        }
    }

    #endregion

    #region Actions - Placing

    /// Where the plate stands once grown out of its button.
    protected LayoutPlateListPlacement Grown() {
        var room = Facts.InBar ? Math.Min(RowHeight * BarRows, RowsRoom) : RowsRoom;
        var rows = Math.Min(ContentHeight, Math.Max(RowHeight * LeastRows, room));
        var height = HeaderHeight + HairlineHeight + rows;
        var top = Drops ? GrowsUp ? Control.Y - DropGap - rows : Control.MaxY + DropGap
            : GrowsUp ? HeaderTop + HeaderHeight - height : HeaderTop;
        return new(new LayoutFrame(X, top, Width, height), GrowsUp, Drops, HeaderHeight, HairlineHeight, rows, ContentHeight);
    }

    #endregion
}
