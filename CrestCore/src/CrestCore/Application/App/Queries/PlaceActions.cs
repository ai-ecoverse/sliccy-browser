using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the buttons of `Piece`, a piece of actions, stand where `Facts` say
/// it draws, without those `Hidden` for now, whose room the rest fill. `Band`
/// is how deep its bar or its row stands, or how wide its rail, which presses
/// reach across. Nothing changes, so a window asks as it draws the piece.
public sealed record PlaceActions(LayoutPiece Piece, LayoutSizingFacts Facts, IReadOnlyList<Guid> Hidden, double Band)
    : Query<LayoutActionPlaces> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutActionPlaces Answer(CrestApp app) => Piece.Component.Places(Facts, Hidden.ToHashSet(), Band);

    #endregion
}
