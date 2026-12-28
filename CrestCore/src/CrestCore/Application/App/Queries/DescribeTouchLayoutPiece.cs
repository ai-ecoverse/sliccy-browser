using CrestCore.Application;

namespace CrestCore.Contracts;

/// As `DescribeLayoutPiece`, the settings of the piece `Id` in the layout its
/// editor stands as `Drawn` asks in a window arranged by touch, without those
/// that change nothing there.
public sealed record DescribeTouchLayoutPiece(StandTouchLayout Drawn, LayoutEditFacts Facts, Guid Id, Guid? Button) : Query<LayoutPieceDescription> {
    #region Actions - Answering

    internal override LayoutPieceDescription Answer(CrestApp app) => Drawn.Layout.Piece(Id) is { } piece
        ? new DescribedPiece(piece, Drawn.Layout, Drawn.Answer(app).Pieces, app.Device.Appearance, app.Device.Platform, Facts, Button).Description()
        : new([], null);

    #endregion
}
