using CrestCore.Application;

namespace CrestCore.Contracts;

/// How the blocks down a side share `Room`, as the platform measures them:
/// each as tall as it is, what grows sharing what is left, and where the
/// side runs short, what grows giving way first, then the tallest.
public sealed record PlaceColumn(IReadOnlyList<LayoutBlockMeasure> Blocks, double Room) : Query<LayoutColumnPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutColumnPlacement Answer(CrestApp app) => new LayoutColumnShare(Blocks).Share(Room);

    #endregion
}
