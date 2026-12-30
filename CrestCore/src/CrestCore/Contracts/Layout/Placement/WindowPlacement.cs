namespace CrestCore.Contracts;

#region Types

/// What a platform knows of how it draws a layout's pieces, wherever in a
/// window they stand: how large it draws a button the address field holds,
/// how tall a piece across both rows of a bar, how tall the widget deck down
/// a side, how far apart the open tabs' rows stand, and how many Spaces the
/// window switches between.
public sealed record LayoutDrawingFacts(
    double HeldWidth, double HeldHeight, double SpanningHeight, double WidgetsHeight, double TabRowPitch, int SpaceCount);

/// What a window tells the core about itself before the core places its
/// layout: its size, the sidebar's kept width and how it shows, whether it
/// shows its page only, how far its columns stand apart, how it draws the
/// layout's pieces, and whether it fills its screen, where its own buttons
/// are away.
public sealed record WindowFacts(
    double Width, double Height, double SidebarWidth, bool SidebarShown, bool SidebarDocked, bool PageOnly, double ColumnGap,
    LayoutDrawingFacts Drawing, bool IsFullScreen = false);

/// An open edge's items in the parts it draws them in. A bar's `Leading` and
/// `Trailing` pieces take both of its rows, at its start and its end, with
/// its rows, or what they hold besides, in its `Body` between them. A side's
/// `Body` pages with the Space: the Space's own pieces with whatever stands
/// among them and beside them on their lines, under what stands in its
/// `Head` and over what stands in its `Foot`. A side with no piece of the
/// Space's own is all `Head`.
public sealed record LayoutEdgeParts(
    IReadOnlyList<LayoutItem> Leading, IReadOnlyList<LayoutItem> Head, IReadOnlyList<LayoutItem> Body,
    IReadOnlyList<LayoutItem> Foot, IReadOnlyList<LayoutItem> Trailing);

/// How an open edge of the window stands: its rows as they stand (a bar's
/// one row in two where the window is too narrow for it, the sidebar's
/// without the pieces it gives the top bar), the pieces a top bar holds in
/// the window's corner for the sidebar that leads with them, the pieces the
/// sidebar gives the top bar whenever it hides, whether it hides until the
/// pointer reveals it, and whether it does so for now, with the sidebar or
/// for the page only, whatever its region says.
///
/// `Frame` is where it stands, a bar's where its own rows do, and where
/// one that hides comes out; `Depth` is how far in from the window's edge
/// the layout and the window stand it, a bar's rows or a side's width
/// before a far side gives way to the page; `Reserve` is how much of the
/// window it takes from the page, nothing while it floats or is away. A
/// sidebar the window docks while it shows its page only takes its width,
/// though `Hides` and `IsConcealed` still say it hides. `Form` is how its
/// pieces stand in it, a side too narrow for its rows drawing as a rail,
/// on the columns of `Grid`. `StartInset` and `EndInset` are how far it
/// stops short of the window's edges along its own length, for what holds
/// the corners there, and `LeadWidth` how far in from the window's edge
/// the pieces in `Lead` reach. `Parts` are its items as it draws them. A
/// side that reaches the window's top starts its first row
/// `HeadStartInset` in from the window's edge, past what a top bar holds
/// in the corner for it, and `HeadEndInset` is how much of that row the
/// window's own buttons stand over, at its end. One that starts with no row
/// there `LeavesTitleBand`, the room that row would take, empty where
/// nothing else would move the window.
public sealed record LayoutEdgePlacement(
    LayoutEdge Edge, IReadOnlyList<LayoutRow> Rows, IReadOnlyList<LayoutPiece> Lead, IReadOnlyList<LayoutPiece> Lends, bool Hides,
    bool IsConcealed, LayoutFrame Frame, double Depth, double Reserve, LayoutForm Form, LayoutGridFacts Grid, double StartInset, double EndInset,
    double LeadWidth, LayoutEdgeParts Parts, double HeadStartInset, double HeadEndInset, bool LeavesTitleBand);

/// A corner where an open side meets an open bar: who holds it for now, as a
/// bar that hides gives its corner back to the side, where it stands, as
/// wide as the side and as deep as the bar, and the row it draws its pieces
/// in where it is a corner of its own, which stops `EndInset` short of the
/// corner's end for the window's own buttons.
public sealed record LayoutCornerPlacement(LayoutCorner Corner, LayoutCornerOwner Owner, LayoutFrame Frame, LayoutRow? Row, double EndInset) {
    #region Variables

    /// The corner's inner tip, where the side's inner edge meets the bar's.
    internal (double X, double Y) Tip =>
        (Corner.Side == LayoutEdge.Leading ? Frame.MaxX : Frame.X, Corner.Bar == LayoutEdge.Top ? Frame.MaxY : Frame.Y);

    #endregion
}

/// The band along the window's top where no top bar is open, which keeps
/// room for the window's own buttons: where it stands, `Reserve`, how much
/// of the window it takes from the page, and the pieces it holds in the
/// window's corner for a sidebar that hides, `LeadWidth` in from the
/// window's edge at most.
public sealed record LayoutCaptionBand(LayoutFrame Frame, double Reserve, IReadOnlyList<LayoutPiece> Lead, double LeadWidth);

/// How the window's own buttons stand where they are no piece of the layout:
/// where, over whatever else reaches there, whether they hide until the
/// pointer reveals them, with the top bar or for the page only, and the band
/// they stand in where no top bar is open.
public sealed record WindowButtonsPlacement(LayoutFrame Frame, bool Hides, LayoutCaptionBand? Band);

/// What the window's edges leave the page: the room between those that take
/// some, before the border a platform draws inside it; whether the address
/// field stands on show as a field, in a bar, a wide side or a corner of its
/// own; and whether the Library opens as a sidebar of its own over the page,
/// as no wide sidebar holds the Space's pieces for it to cover.
public sealed record LayoutStage(LayoutFrame Page, bool ShowsAddressField, bool LibraryStandsAlone);

/// How a component sizes where `Facts` say it stands: a piece's, or a
/// button's the address field holds.
public sealed record LayoutComponentSizing(Guid ComponentId, LayoutSizingFacts Facts, LayoutPieceSizing Sizing);

/// How wide a piece of a row stands as the platform measures it: its least,
/// its full, and whether it grows into whatever room the row leaves. One that
/// shows whole down to a width and as a button below it, as the Spaces do in a
/// touch window's bar, says that width as `Whole`; zero narrows freely.
public sealed record LayoutMeasure(Guid ComponentId, double Least, double Full, bool Grows, double Whole = 0);

/// Where a piece stands along its row: how far from the row's start, how
/// wide, and whether it shows, folded into the row's More menu, or has
/// nothing to show and takes no room.
public sealed record LayoutRowSpot(Guid ComponentId, double X, double Width, bool IsFolded, bool IsHidden);

/// How long an answer about lengths holds: the widths and the sidebar's kept
/// widths strictly between which nothing changes place, wraps, folds or
/// starts to give way, so only lengths change, each range with the other
/// width as it is. A range runs from nothing, or on without end, where
/// nothing turns that way.
public sealed record LayoutHold(double LeastWidth, double MostWidth, double LeastSidebar, double MostSidebar);

/// Where a row's pieces stand along it, and where its More menu stands, from
/// the row's start, while anything is folded into it. `Hold` is the widths
/// of the row between which the same pieces fold, whatever the sidebar's.
public sealed record LayoutRowPlacement(IReadOnlyList<LayoutRowSpot> Spots, double? MoreX, LayoutHold Hold);

/// How tall a block down a side stands as the platform measures it: while
/// its side has room, the least it shrinks to where its side runs short,
/// whether it grows into what its side leaves, and its share of that beside
/// the other blocks that grow.
public sealed record LayoutBlockMeasure(double Height, double Least, bool Grows, int Weight);

/// What placing the pieces down a side needs that only the platform knows:
/// the gap its columns stand apart, how far apart a list's tab rows stand,
/// how tall the shown Space's pinned grid stands and the room round it, how
/// tall the widget deck stands, how many pins and pinned extensions the
/// shown Space has, while an editor sizes one, the piece `StretchId` that
/// stands `StretchLength` long, and how many Spaces the window switches
/// between.
public sealed record LayoutColumnFacts(double ColumnGap, double TabRowPitch, double PinnedHeight, double TileInset,
    double WidgetsHeight, int PinCount, int ExtensionPins, Guid? StretchId, double StretchLength, int SpaceCount);

/// An item down a side over the columns it takes: the first of a wide
/// side's columns it stands over, counting from zero, and how many, how
/// tall it stands there, and whether it grows into what its line is given.
public sealed record LayoutColumnPlace(Guid ItemId, int First, int Columns, double Height, bool Grows);

/// Something down a side: a row, or a line of pieces standing side by side,
/// as tall as its tallest, growing where one of them does, no shorter than
/// the least any of them takes, a row's band across a wide side keeping the
/// room round its cells itself, and its share of what the side leaves
/// beside the other blocks that grow.
public sealed record LayoutColumnBlock(IReadOnlyList<LayoutColumnPlace> Places, bool IsRow, double Height, double Least,
    bool Grows, bool IsBand, int Weight);

/// The blocks down a side, in order.
public sealed record LayoutColumnBlocks(IReadOnlyList<LayoutColumnBlock> Blocks);

/// An item of a line down a side: the first of the side's columns it stands
/// over, counting from zero, and how many it takes.
public sealed record LayoutLinePlace(Guid ItemId, int First, int Columns);

/// A line down a side, the share of what the side has left it takes beside
/// the other lines that grow, and whether it is a row's band across a wide
/// side, which keeps the room round its cells itself.
public sealed record LayoutSideLine(IReadOnlyList<LayoutLinePlace> Places, int Weight, bool IsBand);

/// The lines down a side, in order.
public sealed record LayoutSideLines(IReadOnlyList<LayoutSideLine> Lines);

/// The room round the blocks down a side: above the first, between each and
/// the next, and below the last. `ClearsTitle` where the first stands under
/// the empty band of the window's title bar.
public sealed record LayoutSideRoom(double Top, IReadOnlyList<double> Gaps, double Bottom, bool ClearsTitle);

/// How tall each block down a side stands, in order, and what is left of
/// the side that nothing grows into, which stands before the side's foot.
public sealed record LayoutColumnPlacement(IReadOnlyList<double> Heights, double Leftover);

/// How narrow a side may stand: the least a wide side draws at, every
/// row's pieces that never fold in view, and the least a person drags it to,
/// every piece of its widest row on its columns.
public sealed record LayoutSideMeasure(LayoutEdge Edge, double LeastWideWidth, double DragFloor);

/// How narrow a layout's page and sides may stand.
public sealed record LayoutMeasures(double PageFloor, IReadOnlyList<LayoutSideMeasure> Sides) {
    /// The narrowest the page stands between the sides, whatever its bars
    /// hold.
    public const double LeastPageWidth = 320;
}

/// What a layout says of its own pieces whatever window draws it: the side
/// that is the window's sidebar, or none where no side is open, the pieces
/// no row folds away, the pieces a row's More menu has a row for once the
/// row folds them away, the bars that always show, whatever their regions
/// say of hiding, whether the open tabs stand under the shown Space's title,
/// which folds its saved tabs away, and `InWindow`, the layout as a window
/// draws it where that is not all of it, as a group that holds no button shows
/// only in the editor.
public sealed record LayoutDescription(LayoutEdge? Sidebar, IReadOnlyList<Guid> KeptInView, IReadOnlyList<Guid> OfferedInMore,
    IReadOnlyList<LayoutEdge> KeptShown, bool ShowsSpaceTitle, DeviceLayout? InWindow);

/// A run of columns or cells: how many there are, the room between two, and
/// how far one's start stands from the next.
public sealed record LayoutGridFacts(int Count, double Gap, double Pitch) {
    #region Actions - Measuring

    /// How far `columns` of them reach, from the first's start to the last's
    /// end.
    public double Span(int columns) => columns > 0 ? columns * Pitch - Gap : 0;

    #endregion
}

/// What a platform knows of where a piece stands that sizing it needs: how
/// it stands there, whether in a side, how wide it stands, in how many of a
/// bar's rows, the columns of the row it stands across or of the wide side it
/// stands down and the first of those it stands over, the most pins a Space
/// has here and how many the Space shown has, how far one row of the pinned
/// grid stands from the next and the room between, the rows of the open tabs,
/// and how the pinned grid fills its rows.
public sealed record LayoutResizeFacts(
    LayoutForm Form, bool InSide, double Width, int Lines, LayoutGridFacts? Line, LayoutGridFacts? Across,
    int FirstColumn, int MostPins, int PinCount, double PinnedPitch, double PinnedGap, double TabRowPitch, LayoutPinRows PinRows);

/// How a piece sizes where it stands: the units it may take, or none where
/// it draws its own length; how far one unit's start stands from the next
/// along its run and the room between two; the room its plate keeps round
/// them; the fewest and most of a wide side's columns it may take, where it
/// takes some; the earliest and latest of them its leading edge may stand
/// at, its trailing edge kept, where that edge moves; whether its edge
/// follows its grabber, each row it crosses showing as it goes; and how many
/// pins it holds at its size, where it holds the pinned tabs.
public sealed record LayoutResizing(
    LayoutSpan? Span, double Pitch, double Gap, double Margin, int? LeastColumns, int? MostColumns,
    int? EarliestColumn, int? LatestColumn, bool FollowsGrabber, int? PinsHeld);

/// How far one unit's start stands from the next along a piece's run, the
/// room between two, and the room its plate keeps round them.
public sealed record LayoutSteps(double Pitch, double Gap, double Margin);

/// What a platform knows of where a piece draws that sizing it needs: how
/// it stands there, and whether as a button the address field holds; the
/// columns it stands on; whether it takes both rows of a two-row bar, or
/// `SharesBar`, standing in one of a bar's two rows, where only one row of
/// buttons fits, or `InSide`, along a side of the window, whose rows are
/// lower than a bar's; whether the editor draws it; how far its pins reach along a bar, a row or
/// a rail, where it holds the pinned tabs; and how the platform draws a
/// layout's pieces.
public sealed record LayoutSizingFacts(
    LayoutForm Form, bool IsHeld, LayoutGridFacts Grid, bool SpansRows, bool SharesBar, bool InSide, bool InEditor,
    double? PinReach, LayoutDrawingFacts Drawing);

/// How a piece sizes where it draws: the width it stands at, or nothing
/// where its row decides; the width its units reach while its row has room,
/// and the least it narrows to; whether it takes the room its row or its
/// column leaves; and the height it stands at, or the height its units
/// reach while its side has room, and the least it shrinks to.
public sealed record LayoutPieceSizing(
    double? FixedWidth, double? UnitsWidth, double? LeastWidth, bool GrowsAcross, bool GrowsDown, double? FixedHeight,
    double? UnitsHeight, double? LeastHeight);

/// Where one button of a piece of actions stands: `Frame`, where it draws,
/// and `Press`, where it takes a press. Both are measured from the piece's
/// top and its leading side, which a press reaches past.
public sealed record LayoutActionPlace(Guid CellId, LayoutFrame Frame, LayoutFrame Press);

/// Where the buttons a piece of actions shows stand, in reading order.
public sealed record LayoutActionPlaces(IReadOnlyList<LayoutActionPlace> Places);

/// A split a person may choose for the buttons a piece holds: where each
/// stands in a square one point wide, for a picture of it, and whether the
/// buttons stand that way now.
public sealed record LayoutSplitOffer(LayoutSplit Split, IReadOnlyList<LayoutFrame> Cells, bool IsCurrent);

/// The splits a person may choose from, in order; none for fewer than two
/// buttons. `Cells` is where each button stands now, in order, in a square one
/// point wide.
public sealed record LayoutSplitOffers(IReadOnlyList<LayoutSplitOffer> Splits, IReadOnlyList<LayoutFrame> Cells);

/// Where what is dragged over a group goes in it, or null where the pointer
/// means beside it.
public sealed record LayoutGroupAim(LayoutGroupTarget? Target);

/// Where a carried piece lands with the pointer at `Pointer`, or null where it
/// lands nowhere: the edge it lands along or the corner it lands in, where it
/// does, whether that is another place than the last answer's, and `Lead`, how
/// far past the pointer the piece aims while the spot its buttons opened
/// begins there.
public sealed record LayoutAim(LayoutTarget? Target, LayoutEdge? Along, LayoutCorner? Into, CarryPoint Pointer, CarryPoint Lead, bool IsNew) {
    #region Actions - Following

    /// How far past the pointer `spot`, which this aim's buttons opened, still
    /// begins: all the way where they opened it just now, and otherwise only
    /// ever less, as the pointer nears it, until it is there.
    internal CarryPoint Following(LayoutFrame spot) => new(
        Left(Lead.X, Math.Clamp(Pointer.X, spot.X, spot.MaxX) - Pointer.X), Left(Lead.Y, Math.Clamp(Pointer.Y, spot.Y, spot.MaxY) - Pointer.Y));

    private double Left(double lead, double past) =>
        IsNew ? past : lead * past > 0 ? Math.CopySign(Math.Min(Math.Abs(lead), Math.Abs(past)), past) : 0;

    #endregion
}

#endregion

/// How a window's layout stands at its size: each open edge; the component
/// a page's prompts ask from, `SiteRoute`, or null where the layout has none
/// and each page asks for itself; the Site Controls it holds at its end to
/// ask from, `AskingSiteControls`, where it is an address field that names
/// none; the window's side the Library's own
/// sidebar slides in from, `LibraryEdge`; the address field that turns into
/// the Library's search while the Library is open, `LibrarySearch`: one
/// standing in the side whose pages slide with the Space; the button new
/// files pile on, `NewFilesCarrier`; the corners where an open side meets an
/// open bar; what is left for the page, `Stage`; the columns the bars carry
/// across it, `BarGrid`; how narrow the page and the sides may stand; and how
/// each component sizes where it stands, `Sizings`. The pinned tabs have no
/// sizing here, as how far they reach is each Space's own. `Buttons` is how
/// the window's own buttons stand where the platform keeps them outside the
/// layout, or null where they are a piece or the window shows none. `Hold`
/// is how far the window and its sidebar may widen or narrow with all of it
/// standing the same way. Frames are measured from the window's top and its
/// leading side.
public sealed record WindowPlacement(
    IReadOnlyList<LayoutEdgePlacement> Edges, Guid? SiteRoute, LayoutHeldButton? AskingSiteControls, LayoutEdge LibraryEdge,
    Guid? LibrarySearch, Guid? NewFilesCarrier, IReadOnlyList<LayoutCornerPlacement> Corners, LayoutStage Stage,
    LayoutGrid BarGrid, LayoutMeasures Measures, IReadOnlyList<LayoutComponentSizing> Sizings,
    WindowButtonsPlacement? Buttons, LayoutHold Hold);
