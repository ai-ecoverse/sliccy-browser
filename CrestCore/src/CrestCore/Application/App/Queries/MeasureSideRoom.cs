using CrestCore.Application;

namespace CrestCore.Contracts;

/// The room round the blocks down a side, `Bands` saying in order which of
/// them is a band that keeps the room round itself, where the rest stand
/// `Gap` from what they meet. The side is a rail where `InRail`, stands at
/// the window's top where `ReachesTop`, and starts with a row of buttons
/// where `StartsWithRow`.
public sealed record MeasureSideRoom(IReadOnlyList<bool> Bands, bool InRail, bool ReachesTop, bool StartsWithRow, double Gap)
    : Query<LayoutSideRoom> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutSideRoom Answer(CrestApp app) =>
        LayoutSideColumn.Room(Bands, InRail, ReachesTop, StartsWithRow, Gap);

    #endregion
}
