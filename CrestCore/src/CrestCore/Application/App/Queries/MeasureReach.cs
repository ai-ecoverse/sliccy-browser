using CrestCore.Application;

namespace CrestCore.Contracts;

/// How far `Cells` of what a Space holds reach along the line `Piece` draws
/// in `Form` on `Grid`, in `Lines` of a bar's rows, where it measures its own
/// length from them, as a line eases between two Spaces' during a swipe.
public sealed record MeasureReach(LayoutPiece Piece, LayoutForm Form, LayoutGridFacts Grid, int Lines, int Cells)
    : Query<double> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override double Answer(CrestApp app) => Piece.Component.Reach(Form, Grid, Lines, Cells);

    #endregion
}
