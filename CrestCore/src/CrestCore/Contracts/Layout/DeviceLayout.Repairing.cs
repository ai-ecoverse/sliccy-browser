using CrestCore.Application;

namespace CrestCore.Contracts;

/// Bringing a kept layout up to this build's rules. The rules move from one
/// build to the next: a size narrows, a piece becomes one every layout keeps,
/// an edge is added. A person's layout made under the old ones changes only
/// where it has to, and is never thrown away for it.
public sealed partial record DeviceLayout {
    #region Actions - Repairing

    /// This layout as this build's rules allow it where `buttons` say how the
    /// platform stands the window's, or as it is where it breaks none: every
    /// edge there, each side at the nearest width it may keep, each piece at
    /// the nearest size where it stands, what may stand only once standing
    /// once, no piece the platform doesn't offer, and every piece a layout
    /// keeps placed.
    internal DeviceLayout Repaired(WindowButtonsRule buttons) {
        if (Problem(buttons) is null) return this;
        HashSet<LayoutPart> placed = [];
        var offered = Offered(buttons);
        var layout = this with { Regions = [.. LayoutEdge.All.Select(edge => Repaired(offered.Region(edge), placed))] };
        layout = layout with { Corners = [.. offered.Corners.Select(corner => layout.Repaired(corner, placed))] };
        foreach (var kind in Required(buttons).Where(kind => !placed.Contains(new(kind))))
            layout = layout.Placing(LayoutPiece.New(Guid.NewGuid(), kind), buttons);
        layout = layout.LeadingWithWindowButtons(buttons);
        if (layout.Problem(buttons) == LayoutProblem.MissingSiteRoute)
            layout = layout.Placing(LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.ShowSiteControls), buttons);
        return layout.Pruned();
    }

    /// This layout without the pieces the platform doesn't offer, where
    /// `buttons` say how it stands the window's.
    internal DeviceLayout Offered(WindowButtonsRule buttons) => Revising(piece => buttons.Offers(piece.Kind) ? piece : null);

    /// `region` at a width or a depth it may keep, holding each of its items
    /// as it may stand there, `placed` the parts the layout holds so far.
    private static LayoutRegion Repaired(LayoutRegion region, HashSet<LayoutPart> placed) {
        if (!region.Edge.IsSide) {
            var rows = region.Items.Select(item => item as LayoutRow ?? new LayoutRow(Guid.NewGuid(), [item])).ToList();
            var kept = rows.Take(LayoutEdge.MaximumBarRows).ToList();
            if (rows.Count > kept.Count) kept[^1] = kept[^1] with { Items = [.. rows.Skip(kept.Count - 1).SelectMany(row => row.Items)] };
            return region with { Items = [.. kept.Select(row => Repaired(row, new(region.Edge, false, false, InRow: true), placed))], Extent = kept.Count };
        }
        var extent = LayoutEdge.SettledSideWidth(region.Extent);
        if (extent == 0 && region.Items.Count > 0) extent = LayoutEdge.StandardSideWidth;
        var place = new LayoutPlace(region.Edge, InSideColumn: true, InRail: LayoutEdge.IsRailWidth(extent), InRow: false);
        return region with { Extent = extent, Items = [.. region.Items.Select(item => Repaired(item, place, placed)).OfType<LayoutItem>()] };
    }

    /// `corner`, which holds pieces only while it is one of its own between
    /// a wide side and a bar that are both open; its pieces go otherwise, as
    /// the pieces every layout keeps are placed again.
    private LayoutCornerRegion Repaired(LayoutCornerRegion corner, HashSet<LayoutPart> placed) {
        var side = Region(corner.Corner.Side);
        var stands = corner.Owner.HoldsPieces && side.IsOpen && !side.IsRail && Region(corner.Corner.Bar).IsOpen;
        if (!stands) return corner.Owner.HoldsPieces ? new(corner.Corner, LayoutCornerOwner.Side, []) : corner with { Items = [] };
        var row = Repaired(new LayoutRow(Guid.Empty, corner.Items), new(corner.Corner.Bar, false, false, InRow: true), placed);
        return corner with { Items = row.Items };
    }

    private static LayoutRow Repaired(LayoutRow row, LayoutPlace place, HashSet<LayoutPart> placed) => row with {
        Items = [.. row.Items.SelectMany(item => item is LayoutRow inner ? inner.Items : [item])
            .Select(item => Repaired(item, place, placed)).OfType<LayoutItem>().Take(LayoutRow.MaximumItems)]
    };

    /// `item` as it may stand at `place`, or null where it may not stand
    /// there at all, or stands elsewhere already and may stand only once.
    private static LayoutItem? Repaired(LayoutItem item, LayoutPlace place, HashSet<LayoutPart> placed) {
        if (item is LayoutRow row) return Repaired(row, place with { InSideColumn = false, InRow = true }, placed);
        if (item is not LayoutPiece piece) return item;
        if (piece.Actions is { } actions) {
            // A group goes on without the buttons that stand elsewhere.
            HashSet<LayoutPart> own = [];
            var fresh = actions.Keeping(cell => cell.Command is not { } command
                || (!placed.Contains(LayoutPart.Of(command)) && own.Add(LayoutPart.Of(command))));
            if (fresh is null) return null;
            piece = piece.Grouping(fresh);
        } else if (!piece.Kind.AllowsMany && piece.Parts.Any(placed.Contains)) return null;
        if (piece.Problem(place, [], []) is not null) {
            // Its options go before it does.
            piece = piece.Fitted(place);
            if (piece.Problem(place, [], []) is not null) return null;
        }
        placed.UnionWith(piece.Parts);
        return piece;
    }

    /// The layout with the new `piece` where it first fits.
    private DeviceLayout Placing(LayoutPiece piece, WindowButtonsRule buttons) {
        var problem = Problem(buttons);
        return Places(piece).Select(target => Moving(piece, target, LayoutEditRoom.Designed(LayoutSizes.Pointer)))
            .FirstOrDefault(candidate => candidate != this && candidate.Problem(buttons) != problem) ?? this;
    }

    /// The layout with the window's buttons first on the window's top edge:
    /// at the start of the top bar, or else of the sidebar's first row.
    private DeviceLayout LeadingWithWindowButtons(WindowButtonsRule buttons) {
        if (Problem(buttons) != LayoutProblem.WindowButtonsPlace
            || Pieces().FirstOrDefault(piece => piece.Kind == buttons.Lead) is not { } lead) return this;
        var without = Removing(lead.Id).Layout;
        LayoutEdge[] edges = Region(LayoutEdge.Top).IsOpen ? [LayoutEdge.Top] : [LayoutEdge.Leading, LayoutEdge.Trailing, LayoutEdge.Top];
        return edges.Select(edge => without.Leading(lead, edge)).FirstOrDefault(candidate => candidate.Problem(buttons) is null) ?? this;
    }

    /// The layout with `piece` first in the first row along `edge`, or in a
    /// row of its own there.
    private DeviceLayout Leading(LayoutPiece piece, LayoutEdge edge) => Revising(edge, region => region with {
        Items = region.Items.FirstOrDefault() is LayoutRow row
            ? [row with { Items = [piece, .. row.Items] }, .. region.Items.Skip(1)]
            : [new LayoutRow(Guid.NewGuid(), [piece]), .. region.Items],
        Extent = !edge.IsSide ? Math.Max(1, region.Items.OfType<LayoutRow>().Count())
            : region.Extent > 0 ? region.Extent : LayoutEdge.StandardSideWidth
    });

    #endregion
}
