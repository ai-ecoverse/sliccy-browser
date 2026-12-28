using CrestCore.Application;

namespace CrestCore.Contracts;

/// How the Space switcher `Piece`'s well, drawn in `Form` `Width` wide as
/// `Facts` say, stands `Spaces` Spaces: its rows, each row's share, and the
/// scale they fit at.
public sealed record FitSpaceWell(LayoutPiece Piece, LayoutForm Form, int Spaces, double Width, LayoutSpaceWellFacts Facts)
    : Query<LayoutSpaceWellFit> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutSpaceWellFit Answer(CrestApp app) => new LayoutSpaceSwitcher(Piece).Fit(Form, Spaces, Width, Facts);

    #endregion
}
