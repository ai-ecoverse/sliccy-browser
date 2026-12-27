namespace CrestCore.Contracts;

/// What a wide touch window tells the core of itself: how wide it is, without
/// the system's column, how wide the person keeps its sidebar, whether the
/// sidebar stands beside the page now, and which side it is on; whether the
/// system draws its own column of buttons; the corner the window's own buttons
/// take, opened, as far as it reaches in from where a row starts, or null where
/// it has none, and the edge they stand at, which is the window's right where
/// it reads that way; what the pieces that size to
/// their contents hold; and whether a person arranges it now, so an edge that
/// holds nothing yet stands as room to drop pieces in.
public sealed record TouchWindowFacts(double Width, double SidebarWidth, bool SidebarShown, LayoutEdge Primary,
    bool HasSystemColumn, LayoutFrame? WindowButtons, LayoutEdge ButtonsEdge, bool PlaysMedia, int PinnedTabs, int Spaces, bool IsArranging);

/// Where everything in a wide touch window stands: the side with the open tabs,
/// or the first open one where neither has them; the side across from it, which
/// is never the system's column; the bars; and the column. `ShowsAddress` says
/// the address field is in view as a field, for the palette to grow from.
/// `LibraryStandsAlone` says no wide side pages the Space, so the Library opens
/// as a sheet. `Sizings` are the pieces a person sized, and groups of buttons:
/// any other stands as large as what it holds, as the platform measures it.
public sealed record TouchWindowPlacement(TouchSidePlacement? Sidebar, TouchSidePlacement? OtherSide,
    TouchBarPlacement? Top, TouchBarPlacement? Bottom, TouchColumnPlacement? Column, bool ShowsAddress, bool LibraryStandsAlone,
    IReadOnlyList<TouchPieceSizing> Sizings);

/// How the piece `PieceId` stands where a person sized it. Across a row it is
/// `Width` wide while the row has room, or `GrowsAcross` into what the row
/// leaves, and narrows to `LeastWidth`. Down a side it is `Height` tall, or as
/// tall as `TileRows` rows of pinned tiles, or `GrowsDown` into what the side
/// leaves; how wide it is there its line says.
public sealed record TouchPieceSizing(Guid PieceId, double? Width, double? LeastWidth, bool GrowsAcross, double? Height, int? TileRows,
    bool GrowsDown);

/// How a side stands: a rail of icons or a wide side, `Width` wide, between the
/// narrowest and the widest a person may drag it. At the window's leading edge
/// it makes room for the window's own buttons: its first row starts `HeadInset`
/// in, beside them, or the whole side starts `TopInset` down, under them.
/// `Parts` are what pages with the Space, and what stands over and under it,
/// on the columns of `Grid`.
public sealed record TouchSidePlacement(LayoutEdge Edge, bool IsRail, double Width, double LeastWidth, double MostWidth,
    double HeadInset, double TopInset, LayoutEdgeParts Parts, LayoutGrid Grid);

/// How a bar stands between the sides: its rows, which start `StartInset` in
/// from the bar's own start where the window's buttons stand over it.
public sealed record TouchBarPlacement(LayoutEdge Edge, IReadOnlyList<TouchBarRow> Rows, double StartInset);

/// A row of a bar: the pieces in it, in order, and those a More menu at its end
/// holds because the row has no room for them, which may be the pinned tabs or
/// the Spaces as well as buttons. A piece with nothing to show, such as Now
/// Playing while nothing plays, stays among `Shown` and takes no room.
public sealed record TouchBarRow(Guid Id, IReadOnlyList<LayoutPiece> Shown, IReadOnlyList<LayoutPiece> InMore);

/// What the system's column holds: the buttons at its top, and after the first
/// room between them, those at its bottom. Any other room a person put there
/// stays among `Lower`, where it pushes nothing apart.
public sealed record TouchColumnPlacement(LayoutEdge Edge, IReadOnlyList<LayoutPiece> Upper, IReadOnlyList<LayoutPiece> Lower);
