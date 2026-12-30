using CrestCore.Contracts;

namespace CrestCore.Application;

/// A bar of a window as the pass resolves it: its region, its own rows, the
/// rows it stands its pieces in, its one row in two where the window is too
/// narrow for it, what it holds in the window's corner for the sidebar and
/// how far in from the window's edge that reaches, how far its rows stop
/// short of the window's two edges, and whether it hides.
internal sealed record WindowBar(LayoutRegion Region, IReadOnlyList<LayoutRow> Rows, IReadOnlyList<LayoutRow> Lines,
    IReadOnlyList<LayoutPiece> Lead, double LeadWidth, double StartInset, double EndInset, bool Hides, bool IsConcealed) {
    #region Variables

    /// How far its edge reaches while a person drags it in the layout editor,
    /// whatever its rows take.
    public double? Reach { get; init; }

    /// How deep it stands: with the rows it draws, or as far as it reaches.
    public double Depth => Reach ?? LayoutEdge.BarDepth(Lines.Count);

    /// How much of the window's height it takes from the page.
    public double Reserve => Hides ? 0 : Depth;

    /// Its items in the parts it draws them in. Only a bar of two rows of
    /// its own has pieces that take both, the run of them that starts its
    /// first row and the run that ends it; anywhere else they stand in their
    /// row.
    private LayoutEdgeParts Parts {
        get {
            if (Rows.Count != LayoutEdge.MaximumBarRows) return new([], [], [.. Lines], [], []);
            static bool Spans(LayoutItem item) => item is LayoutPiece { SpansBarRows: true };
            var first = Lines[0];
            var leading = first.Items.TakeWhile(Spans).ToList();
            var rest = first.Items.Skip(leading.Count).ToList();
            var trailing = rest.AsEnumerable().Reverse().TakeWhile(Spans).Reverse().ToList();
            return new(leading, [], [first with { Items = [.. rest.SkipLast(trailing.Count)] }, .. Lines.Skip(1)], [], trailing);
        }
    }

    #endregion

    #region Actions - Placing

    /// How the bar stands in `window` on the columns of `grid`.
    public LayoutEdgePlacement Placed(LayoutFrame window, LayoutGrid grid) =>
        new(Region.Edge, Lines, Lead, Lends: [], Hides, IsConcealed,
            Region.Edge.Strip(window.Inset(leading: StartInset, trailing: EndInset), Depth), Depth, Reserve, LayoutForm.Row, grid.Facts,
            StartInset, EndInset, LeadWidth, Parts, HeadStartInset: 0, HeadEndInset: 0, LeavesTitleBand: false);

    #endregion
}
