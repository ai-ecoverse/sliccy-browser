using CrestCore.Application;

namespace CrestCore.Contracts;

/// The ways the buttons of `Piece` may divide it, each with a picture of it.
/// One that shows them as they stand is current, though the piece may keep
/// another split its buttons are too few or too many for.
public sealed record OfferLayoutSplits(LayoutPiece Piece) : Query<LayoutSplitOffers> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutSplitOffers Answer(CrestApp app) => new([.. Piece.Actions?.SplitOffers() ?? []], Piece.Actions?.Parts ?? []);

    #endregion
}
