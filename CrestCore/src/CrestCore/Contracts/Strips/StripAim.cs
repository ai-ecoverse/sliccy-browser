namespace CrestCore.Contracts;

#region Types

/// How far the item in the place `Slot` moves aside, across from its strip's
/// leading end and down, as an interface that mirrors what it places reads an
/// offset.
public sealed record StripShift(int Slot, double X, double Y);

#endregion

/// Where an item carried along a strip would land, and how the rest make room
/// for it.
///
/// `Index` is its place among the rest, or null where it is over none, and
/// `Shifts` the items that move aside now. The last item of a full strip
/// another is brought into has no place left and goes. `Landing` is where the
/// item settles, let go now: in the place it aims at, or back in its own, and
/// null for one that leaves the strip or has no place in it. Letting go there
/// `TakesOut` the item, or `Moves` it to `Index`; neither changes nothing.
public sealed record StripAim(int? Index, IReadOnlyList<StripShift> Shifts, LayoutFrame? Landing, bool TakesOut, bool Moves) {
    #region Actions - Reflecting

    /// The aim as `StripScene.Reflected` turns the strip it was over. Which
    /// place it names stays as it is, and so do the shifts, which count from
    /// the leading end either way. Its own inverse.
    internal StripAim Reflected() => this with { Landing = Landing?.Reflected() };

    #endregion
}
