using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// One edge of the window and what it holds. A side's `Extent` is its width
/// in points, zero when closed; a bar's is its row count, which its rows
/// match. `AutoHides` keeps the edge out of the way until the pointer reaches
/// it or a command shows it; on a closed top edge it says so of the band that
/// keeps room for the window's own buttons, where the platform has one.
/// `HidesWithSidebar` takes the edge out of the way with the sidebar too, while
/// the sidebar is hidden.
public sealed record LayoutRegion(LayoutEdge Edge, double Extent, bool AutoHides, IReadOnlyList<LayoutItem> Items,
    bool HidesWithSidebar = false) {
    #region Static Variables

    /// The most pieces and kept items one edge holds, in its rows or not.
    internal const int MaximumItems = 24;

    #endregion

    #region Variables

    /// Whether the region shows at all.
    internal bool IsOpen => Edge.IsSide ? Extent > 0 : Items.Count > 0;

    /// Whether the region is a side drawn as a rail of icons.
    internal bool IsRail => Edge.IsSide && LayoutEdge.IsRailWidth(Extent);

    #endregion

    #region Actions - Checking

    /// The first rule the region breaks, counting what it holds into `parts`
    /// and identities into `identities`, or null.
    internal LayoutProblem? Problem(List<LayoutPart> parts, HashSet<Guid> identities) {
        if (Edge.IsSide && !LayoutEdge.IsSideWidth(Extent)) return LayoutProblem.SideWidth;
        if (!Edge.IsSide && Items.Count > LayoutEdge.MaximumBarRows) return LayoutProblem.TooManyRows;
        if (Edge.IsSide && Extent == 0 && Items.Count > 0) return LayoutProblem.ClosedEdgeHoldsPieces;
        if (Items.Sum(item => item.Descendants().Count(inner => inner is not LayoutRow)) > MaximumItems) return LayoutProblem.TooManyPieces;
        var place = new LayoutPlace(Edge, InSideColumn: Edge.IsSide, InRail: IsRail, InRow: false);
        foreach (var item in Items) {
            if (!Edge.IsSide && item is not LayoutRow) return LayoutProblem.BarHoldsRows;
            if (item.Problem(place, parts, identities) is { } problem) return problem;
        }
        return null;
    }

    /// The region without a side's empty rows of buttons, and a bar's
    /// extent its rows. A bar keeps a row it holds nothing in, and a side
    /// its width while it holds nothing, as room to drop pieces in, until a
    /// person closes them. Nothing a person placed is dropped.
    internal LayoutRegion Pruned() {
        if (!Edge.IsSide) return this with { Extent = Items.Count };
        return this with { Items = [.. Items.Select(item => item.Pruned()).OfType<LayoutItem>()] };
    }

    #endregion

    #region Actions - Showing

    /// The region without a bar's rows that hold nothing but empty room, and
    /// closed where it is a side that holds nothing else.
    internal LayoutRegion WithoutEmptyRoom() {
        var held = Items.Where(item => item.Pieces().Any(piece => !piece.Kind.Role.IsEmptyRoom)).ToList();
        if (held.Count == 0) return this with { Extent = 0, Items = [] };
        return Edge.IsSide ? this : this with { Extent = held.Count, Items = held };
    }

    #endregion

    #region Actions - Equality

    public bool Equals(LayoutRegion? other) =>
        other is not null && Edge == other.Edge && Extent.Equals(other.Extent) && AutoHides == other.AutoHides
        && HidesWithSidebar == other.HidesWithSidebar && Items.SequenceEqual(other.Items);

    public override int GetHashCode() => HashCode.Combine(Edge, Extent, AutoHides, HidesWithSidebar, Items.Count);

    #endregion
}

/// One corner of the window and what holds it: its side, its bar, or the
/// corner itself, which then holds `Items`, pieces in a row. A corner its
/// side holds holds nothing of its own.
public sealed record LayoutCornerRegion(LayoutCorner Corner, LayoutCornerOwner Owner, IReadOnlyList<LayoutItem> Items) {
    #region Actions - Checking

    /// The first rule the corner breaks in `layout`, counting what it holds
    /// into `parts` and identities into `identities`, or null. A corner holds
    /// pieces only as a section of its own, which stands only where its side
    /// is open and wide enough to hold a row, and its bar is open.
    internal LayoutProblem? Problem(DeviceLayout layout, List<LayoutPart> parts, HashSet<Guid> identities) {
        if (!Owner.HoldsPieces && Items.Count > 0) return LayoutProblem.CornerPlace;
        var side = layout.Region(Corner.Side);
        if (Owner.HoldsPieces && !(side.IsOpen && !side.IsRail && layout.Region(Corner.Bar).IsOpen))
            return LayoutProblem.CornerPlace;
        if (Items.Count > LayoutRow.MaximumItems) return LayoutProblem.TooManyPieces;
        var place = new LayoutPlace(Corner.Bar, InSideColumn: false, InRail: false, InRow: true);
        foreach (var item in Items)
            if (item.Problem(place, parts, identities) is { } problem) return problem;
        return null;
    }

    #endregion

    #region Actions - Equality

    public bool Equals(LayoutCornerRegion? other) =>
        other is not null && Corner == other.Corner && Owner == other.Owner && Items.SequenceEqual(other.Items);

    public override int GetHashCode() => HashCode.Combine(Corner, Owner, Items.Count);

    #endregion
}

#endregion

/// How this device lays out a browser window's chrome: four edges around the
/// page, each holding pieces, and the corners where they meet, each held by
/// its side unless `Corners` gives it to its bar or to itself. It is
/// device-local and never synced.
///
/// `Revision` counts every change, so an editor that read an older revision
/// cannot overwrite a newer one. Until the person first customizes it, the
/// layout is the one today's settings describe (`IsCustomized` false), which
/// follows them as they change. `IsReadOnly` marks a layout a later build
/// wrote, which this build shows as today's settings describe and never
/// overwrites. `Schema` is the version of the document's shape.
public sealed partial record DeviceLayout(int Schema, long Revision, bool IsCustomized, bool IsReadOnly, IReadOnlyList<LayoutRegion> Regions,
    IReadOnlyList<LayoutCornerRegion> Corners) {
    #region Static Variables

    /// The document shape this build reads and writes.
    public const int CurrentSchema = 1;

    /// The highest revision a layout may reach: the largest whole number every
    /// platform's reader keeps exactly. A layout there takes no more changes.
    public const long MaximumRevision = 9_007_199_254_740_991;

    #endregion

    #region Actions - Regions

    /// The region at `edge`, or a closed one where the layout holds none.
    public LayoutRegion Region(LayoutEdge edge) => Regions.FirstOrDefault(region => region.Edge == edge) ?? new(edge, 0, false, []);

    /// The corner `corner` as the layout holds it: its side's unless the
    /// layout gives it away.
    public LayoutCornerRegion Corner(LayoutCorner corner) =>
        Corners.FirstOrDefault(held => held.Corner == corner) ?? new(corner, LayoutCornerOwner.Side, []);

    /// The side the window's sidebar stands on: the one holding the open
    /// tabs, or else the first side open. Null in a layout with no side.
    internal LayoutRegion? Sidebar {
        get {
            var tabs = TabsSide;
            var sides = Regions.Where(region => region.Edge.IsSide && region.IsOpen).ToList();
            return sides.FirstOrDefault(region => region.Edge == tabs) ?? sides.FirstOrDefault();
        }
    }

    /// The side the open tabs stand on, or null where a bar holds them.
    internal LayoutEdge? TabsSide => Regions.FirstOrDefault(region => region.Edge.IsSide && region.IsOpen
        && region.Items.SelectMany(item => item.Pieces()).Any(piece => piece.Kind == LayoutPieceKind.OpenTabs))?.Edge;

    /// Whether the bar along `bar` always shows: one beside a corner that
    /// holds pieces of its own, which would otherwise stand alone.
    internal bool KeepsShown(LayoutEdge bar) => Corners.Any(corner => corner.Corner.Bar == bar && corner.Owner.HoldsPieces);

    /// Whether the open tabs stand under the shown Space's title, which folds
    /// its saved tabs away: down a wide side, unless they hide it. Anywhere
    /// else nothing opens the saved tabs again, so they always show.
    internal bool ShowsSpaceTitle => Regions.Any(region => region.Edge.IsSide && !region.IsRail && region.Items.Any(item =>
        item is LayoutPiece piece && piece.Component.HasTitle && !piece.HidesTitle));

    /// Every piece the layout holds, in edge order, then its corners'.
    internal IEnumerable<LayoutPiece> Pieces() =>
        Regions.SelectMany(region => region.Items.SelectMany(item => item.Pieces()))
            .Concat(Corners.SelectMany(corner => corner.Items.SelectMany(item => item.Pieces())));

    /// The piece `id`, or null where the layout holds none.
    internal LayoutPiece? Piece(Guid id) => Pieces().FirstOrDefault(piece => piece.Id == id);

    /// Every piece that stands in a bar, a wide side or a corner of its own,
    /// so all but a rail's.
    private IEnumerable<LayoutPiece> PiecesOffRails() =>
        Regions.Where(region => !region.IsRail).SelectMany(region => region.Items).Concat(Corners.SelectMany(corner => corner.Items))
            .SelectMany(item => item.Pieces());

    /// Whether a window keeps `piece` in view however little room its row
    /// has: what every layout must keep, the site's controls, and the address
    /// field where no site controls stand on their own.
    internal bool KeepsInView(LayoutPiece piece) =>
        piece.Kind.IsRequired || piece.IsSiteControls || (piece.Kind.HoldsButtons && !Pieces().Any(held => held.IsSiteControls));

    /// The piece, button of a group or held button that runs `command`, or null where the layout
    /// places it nowhere.
    internal Guid? Button(BrowserCommand command) =>
        Pieces().SelectMany(piece => piece.Buttons).Where(button => button.Command == command).Select(button => (Guid?)button.Id).FirstOrDefault();

    /// Every item the layout holds, rows' items too, its corners' among them.
    internal IEnumerable<LayoutItem> Descendants() =>
        Regions.SelectMany(region => region.Items).Concat(Corners.SelectMany(corner => corner.Items))
            .SelectMany(item => item.Descendants());

    #endregion

    #region Actions - Checking

    /// The first rule this layout breaks where `buttons` say how the
    /// platform stands the window's, or null when it may be kept. The whole
    /// layout is checked, not only what changed.
    internal LayoutProblem? Problem(WindowButtonsRule buttons) {
        if (EdgeProblem() is { } missing) return missing;
        List<LayoutPart> parts = [];
        HashSet<Guid> identities = [];
        foreach (var region in Regions)
            if (region.Problem(parts, identities) is { } problem) return problem;
        foreach (var corner in Corners)
            if (corner.Problem(this, parts, identities) is { } problem) return problem;
        if (parts.Any(part => !buttons.Offers(part.Kind))) return LayoutProblem.NoForm;
        if (parts.GroupBy(part => part).Any(group => !group.Key.Kind.AllowsMany && group.Count() > 1)) return LayoutProblem.RepeatedPiece;
        if (Required(buttons).FirstOrDefault(kind => !parts.Contains(new(kind))) is { } left) return left.Missing;
        // An address field shows its sites' requests through the Site
        // Controls, its own or the layout's. In a layout with neither, and
        // where the field is a rail's search button, each page asks for
        // itself.
        if (!AsksForSite && PiecesOffRails().Any(piece => piece.Kind.HoldsButtons)) return LayoutProblem.MissingSiteRoute;
        return buttons.Problem(this);
    }

    /// The kinds every layout keeps where `buttons` say how the platform
    /// stands the window's.
    internal static IEnumerable<LayoutPieceKind> Required(WindowButtonsRule buttons) =>
        LayoutPieceKind.All.Where(buttons.Keeps);

    /// Whether a page's prompts have a place to ask from in the window's
    /// chrome.
    private bool AsksForSite {
        get {
            static bool Asks(IReadOnlyList<LayoutItem> items, bool inRail) =>
                items.SelectMany(item => item.Pieces()).Any(piece => piece.Component.AsksForSite(inRail));
            return Regions.Any(region => Asks(region.Items, region.IsRail)) || Corners.Any(corner => Asks(corner.Items, inRail: false));
        }
    }

    /// `MissingEdge` unless the layout holds each edge exactly once and each
    /// corner at most once, as it comes, before anything is pruned.
    internal LayoutProblem? EdgeProblem() =>
        Regions.Count != LayoutEdge.All.Count || LayoutEdge.All.Any(edge => Regions.Count(region => region.Edge == edge) != 1)
            || LayoutCorner.All.Any(corner => Corners.Count(held => held.Corner == corner) > 1)
            ? LayoutProblem.MissingEdge : null;

    /// This layout without a side's empty rows, every bar sized to its rows,
    /// and only the corners its sides don't hold between a side and a bar
    /// still open: what an edit keeps once it is done. A
    /// corner whose side or bar closes goes back to its side, so the bar
    /// opens again beside a side that reaches the corner; one that still
    /// holds pieces stays, for the check to refuse.
    internal DeviceLayout Pruned() {
        var regions = LayoutEdge.All.Select(edge => Region(edge).Pruned()).ToList();
        bool IsOpen(LayoutEdge edge) => regions.First(region => region.Edge == edge).IsOpen;
        return this with {
            Regions = regions,
            Corners = [.. LayoutCorner.All.Select(Corner).Where(corner => corner.Items.Count > 0
                || (corner.Owner != LayoutCornerOwner.Side && IsOpen(corner.Corner.Side) && IsOpen(corner.Corner.Bar)))]
        };
    }

    #endregion

    #region Actions - Showing

    /// The layout as a window draws it: without the groups that hold nothing,
    /// which take no room there, the rows that hold nothing else, or an edge
    /// that holds nothing but those. A corner of its own that holds nothing
    /// else goes back to its side. An edge a corner's own pieces stand by stays
    /// open for them.
    internal DeviceLayout InWindow() {
        if (!Pieces().Any(piece => piece.HoldsNothing)) return this;
        var layout = Revising(piece => piece.HoldsNothing ? null : piece);
        return (layout with {
            Regions = [.. Regions.Select(region => layout.InWindow(region))],
            Corners = [.. layout.Corners.Where(corner => !HoldsOnlyEmptyGroups(Corner(corner.Corner).Items))]
        }).Pruned();
    }

    /// Whether `items` are groups that hold nothing, and at least one.
    private static bool HoldsOnlyEmptyGroups(IReadOnlyList<LayoutItem> items) =>
        items.Count > 0 && items.All(item => item is LayoutPiece { HoldsNothing: true });

    /// The edge `was`, which this layout has without the groups that hold
    /// nothing, without the rows they leave empty.
    private LayoutRegion InWindow(LayoutRegion was) {
        var region = Region(was.Edge);
        var emptied = was.Items.OfType<LayoutRow>().Where(row => HoldsOnlyEmptyGroups(row.Items)).Select(row => row.Id).ToHashSet();
        if (emptied.Count == 0) return region;
        var left = region.Items.Where(item => !emptied.Contains(item.Id)).ToList();
        if (left.Count > 0) return region with { Items = left };
        var holdsCorner = Corners.Any(corner => corner.Items.Count > 0 && (corner.Corner.Bar == was.Edge || corner.Corner.Side == was.Edge));
        return holdsCorner ? region : region with { Extent = 0, Items = left };
    }

    #endregion

    #region Actions - Comparing

    /// Whether this layout and `other` place the same pieces alike: each edge
    /// a rail or wide, hiding alike and holding the same parts at the same
    /// sizes in order, and each corner held alike, whatever their identities
    /// and the exact widths of their sides.
    internal bool ArrangesAlike(DeviceLayout other) {
        var (own, others) = (Arrangement(), other.Arrangement());
        return own.Regions.SequenceEqual(others.Regions) && own.Corners.SequenceEqual(others.Corners);
    }

    /// The layout with no identities and every wide side as wide as another.
    private DeviceLayout Arrangement() => this with {
        Regions = [.. LayoutEdge.All.Select(Region).Select(region => region with {
            Extent = !region.Edge.IsSide || !region.IsOpen ? region.Extent
                : region.IsRail ? LayoutEdge.RailMinimumWidth : LayoutEdge.StandardSideWidth,
            Items = [.. region.Items.Select(item => item.Anonymous())]
        })],
        Corners = [.. LayoutCorner.All.Select(Corner).Select(corner => corner with { Items = [.. corner.Items.Select(item => item.Anonymous())] })]
    };

    #endregion

    #region Actions - Held buttons

    /// This layout with each address field that names no buttons of its own
    /// holding today's, as the field names them. A field that names them
    /// keeps them, so an edit moves the button a field shows and keeps the
    /// others.
    internal DeviceLayout NamingHolds(bool showsCopyLink) {
        var placed = Pieces().SelectMany(piece => piece.Parts).ToHashSet();
        return Pieces().Select(piece => (Piece: piece, Named: piece.Component.Named(placed, showsCopyLink)))
            .Where(pair => !ReferenceEquals(pair.Named, pair.Piece))
            .Aggregate(this, (layout, pair) => layout.Resizing(pair.Named));
    }

    #endregion

    #region Actions - Compatibility

    /// The layout today's settings describe, at `revision`: today's chrome
    /// (`LayoutPreset.Today`) where `buttons` say how the platform stands the
    /// window's, the sidebar on its side and the address field in it or
    /// across the top. Its pieces keep the same identities each time, so an
    /// editor's changes stay attached to them.
    internal static DeviceLayout Compatible(DeviceAppearance appearance, long revision, WindowButtonsRule buttons) {
        ArgumentNullException.ThrowIfNull(appearance);
        var primary = appearance.SidebarOnRight ? LayoutEdge.Trailing : LayoutEdge.Leading;
        var today = LayoutPreset.Today(primary, fieldOnTop: appearance.AddressBarPlacement.ShowsBarInPageCards, buttons);
        return new DeviceLayout(CurrentSchema, revision, IsCustomized: false, IsReadOnly: false, [
            .. LayoutEdge.All.Select(edge => today.FirstOrDefault(region => region.Edge == edge) is { } region
                ? region with { Items = [.. region.Items.Select((item, index) => Compatible(item, region, index))] }
                : new LayoutRegion(edge, 0, false, []))
        ], buttons.Corners(today)).Offered(buttons);
    }

    /// `item`, standing `index` places into `region` of today's chrome, with
    /// the identity it keeps every time it is made.
    private static LayoutItem Compatible(LayoutItem item, LayoutRegion region, int index) => item switch {
        LayoutPiece { Actions.Cells: [{ Command: { } command }] } => LayoutPiece.Running(LayoutFixedIds.Compatible(LayoutPart.Of(command)), command),
        LayoutPiece { Actions: { Cells: [{ Command: { } first }, ..] } actions } group => group with {
            Id = LayoutFixedIds.CompatibleGroup(first),
            Actions = actions with {
                Cells = [.. actions.Cells.Select(cell => cell.Command is { } command ? cell with { Id = LayoutFixedIds.CompatibleButton(command) } : cell)]
            }
        },
        LayoutPiece piece => piece with { Id = LayoutFixedIds.Compatible(new LayoutPart(piece.Kind)) },
        LayoutRow row => row with {
            Id = !region.Edge.IsSide ? LayoutFixedIds.BarRow : index == 0 ? LayoutFixedIds.LightsRow : LayoutFixedIds.FootRow,
            Items = [.. row.Items.Select(held => held is LayoutPiece { Kind.Role.IsEmptyRoom: true } room
                ? room with { Id = LayoutFixedIds.LightsSpace } : Compatible(held, region, index))]
        },
        _ => item
    };

    #endregion

    #region Actions - Equality

    public bool Equals(DeviceLayout? other) =>
        other is not null && Schema == other.Schema && Revision == other.Revision && IsCustomized == other.IsCustomized
            && IsReadOnly == other.IsReadOnly && Regions.SequenceEqual(other.Regions) && Corners.SequenceEqual(other.Corners);

    public override int GetHashCode() => HashCode.Combine(Schema, Revision, IsCustomized, Regions.Count, Corners.Count);

    #endregion
}
