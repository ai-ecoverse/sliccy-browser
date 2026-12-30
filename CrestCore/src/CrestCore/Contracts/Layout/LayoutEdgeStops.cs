namespace CrestCore.Contracts;

/// A depth an edge of the window may settle at: how deep it stands there, in
/// points; the `Extent` the layout keeps for it, a side's width or a bar's
/// rows; and how deep a drag brings it in `From`.
public sealed record LayoutEdgeStop(double Depth, double Extent, double From);

/// Every depth the edge along an edge may settle at as a person drags it,
/// from the least. Where what stands along it keeps it from going further
/// back, `Refused` is the depth it would settle at next, and `Keepers` are
/// the pieces that keep it.
public sealed record LayoutEdgeStops(IReadOnlyList<LayoutEdgeStop> Stops, double? Refused, IReadOnlyList<Guid> Keepers);
