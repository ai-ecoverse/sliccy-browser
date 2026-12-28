using CrestCore.Application;

namespace CrestCore.Contracts;

/// How the open tabs `Entries` share `Room` across a bar, the room the strip
/// leaves its chips once its own ends and buttons have theirs.
public sealed record FitOpenTabs(IReadOnlyList<LayoutStripEntry> Entries, double Room) : Query<LayoutStripFit> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutStripFit Answer(CrestApp app) => LayoutOpenTabs.Fit(Entries, Room);

    #endregion
}
