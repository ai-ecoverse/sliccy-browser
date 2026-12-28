using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Layout` as `Edit` leaves it, and whether the bar or its column has no
/// room for that where `Facts` say what the screen has. Nothing changes, so
/// an editor asks while a piece is carried, before it keeps the change.
public sealed record EditBar(BarLayout Layout, BarEdit Edit, BarFacts Facts) : Query<BarEdited> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override BarEdited Answer(CrestApp app) => Edit.Tried(Layout, Facts);

    #endregion
}
