namespace CrestCore.Contracts;

/// A strip as a platform measured it with nothing carried, in points from the
/// window's top-left corner or from any other the pointer counts from too:
/// the place of each item in order, then those it shows empty; the `Bounds`
/// the places share; how far beside them, `Reach`, the middle of a carried
/// item is still over a strip an item may leave; and whether the strip reads
/// right to left, its first place standing at its right end. Frames count
/// from the left either way, and a strip that keeps its order left to right in
/// every language says so.
public sealed record StripScene(StripKind Kind, IReadOnlyList<LayoutFrame> Slots, LayoutFrame Bounds, double Reach, bool ReadsRightToLeft) {
    #region Actions - Reflecting

    /// The strip turned round, so one that reads right to left stands as one
    /// that reads left to right would. Its own inverse.
    internal StripScene Reflected() => this with {
        Slots = [.. Slots.Select(slot => slot.Reflected())],
        Bounds = Bounds.Reflected(),
        ReadsRightToLeft = !ReadsRightToLeft,
    };

    #endregion
}
