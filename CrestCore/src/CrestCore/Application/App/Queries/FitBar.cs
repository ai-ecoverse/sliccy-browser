using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a screen shows of `Layout` where `Facts` say what it has room for.
/// Nothing changes, so a window asks as often as it draws the bar, and an
/// editor asks for the bar it draws.
public sealed record FitBar(BarLayout Layout, BarFacts Facts) : Query<BarFitted> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override BarFitted Answer(CrestApp app) => new BarFit(Layout, Facts).Fitted;

    #endregion
}
