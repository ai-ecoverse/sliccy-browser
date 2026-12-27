using CrestCore.Application;

namespace CrestCore.Contracts;

/// How `Piece` sizes where `Facts` say it draws: the width and height it
/// stands at, or those its units reach and the least it gives way to, and
/// whether it takes what its row or column leaves. Nothing changes, so a
/// window asks as it draws each piece.
public sealed record MeasureSizing(LayoutPiece Piece, LayoutSizingFacts Facts) : Query<LayoutPieceSizing> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutPieceSizing Answer(CrestApp app) => Piece.Component.Sizing(Facts);

    #endregion
}
