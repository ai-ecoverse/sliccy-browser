using CrestCore.Application;

namespace CrestCore.Contracts;

/// The pieces a person may still add to `Layout`, for the touch editor's tray:
/// each that stands nowhere in it, and room between pieces, which may always be
/// added.
public sealed record OfferTouchPieces(DeviceLayout Layout) : Query<TouchPieceOffers> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override TouchPieceOffers Answer(CrestApp app) => new([.. TouchLayoutPiece.All.Where(piece => piece.IsOffered(Layout))]);

    #endregion
}
