namespace CrestCore.Contracts;

/// What a list a button opens grows out of, as the platform lays it out: the
/// button at `Control`, standing in `Form`, `InBar` where that is across a
/// bar or held in the address field, in a region `Width` by `Height`, which
/// stands against the window's leading edge where `OpensTrailing`.
public sealed record LayoutButtonListFacts(
    LayoutFrame Control, LayoutForm Form, bool InBar, double Width, double Height, bool OpensTrailing);

/// Where a button's own plate stands once grown into its list: `Frame`,
/// growing up from a foot where `GrowsUp`; a header over the button's row,
/// `HeaderHeight` tall, or none where the list `Drops` clear of the button;
/// a `Hairline`; then its rows in `RowsHeight` of their `ContentHeight`,
/// scrolling where that is more.
public sealed record LayoutPlateListPlacement(
    LayoutFrame Frame, bool GrowsUp, bool Drops, double HeaderHeight, double Hairline, double RowsHeight,
    double ContentHeight);

/// Where the Space Selector's list stands once grown, and its rows in it:
/// each `RowHeight` tall and `RowGap` from the next, `Inset` inside the
/// plate.
public sealed record LayoutSpacesListPlacement(LayoutPlateListPlacement Plate, double RowHeight, double RowGap, double Inset);

/// Where the Extensions list stands once grown, and the title in its header:
/// from `TitleX` in the plate, `TitleWidth` wide, clear of the button where
/// that stands in the header.
public sealed record LayoutExtensionsListPlacement(LayoutPlateListPlacement Plate, double TitleX, double TitleWidth);

/// Where the Library's list of downloads stands beside its button: its
/// leading edge at `X`, `Width` wide, its edge nearest the button at
/// `NearEdge`, growing up from there where `GrowsUp`, its rows `Inset` in
/// from its edges.
public sealed record LayoutLibraryListPlacement(double X, double Width, double NearEdge, bool GrowsUp, double Inset);
