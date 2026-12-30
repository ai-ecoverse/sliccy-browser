using CrestCore.Application;

namespace CrestCore.Contracts;

/// The settings of the piece `Id` in the layout its editor stands as `Drawn`
/// asks, where `Facts` are what an edit of it needs and `Button` is the
/// button picked in it, where it is a group. It has none in a layout that
/// doesn't hold it.
public sealed record DescribeLayoutPiece(StandLayout Drawn, LayoutEditFacts Facts, Guid Id, Guid? Button) : Query<LayoutPieceDescription> {
    #region Actions - Answering

    internal override LayoutPieceDescription Answer(CrestApp app) =>
        Drawn.Layout.Piece(Id) is { } piece
            ? new DescribedPiece(piece, Drawn.Layout, Drawn.Answer(app).Pieces, app.Device.Appearance, app.Device.Platform, Facts, Button).Description() : new([], null);

    #endregion
}
